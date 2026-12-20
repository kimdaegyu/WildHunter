# TASK-132: Biome Surface Quality Upgrade & Batch 1–3 Environment Prefab Wiring

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(all Luau types, material lookup tables, prefab mappings, placement formulas, and unit test assertions are explicitly specified below; also works directly in local `Codex`)*
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex adapter integration issue.
- **Status**: TODO
- **Pillar**: HackAndSlash / Infra

## 1. Goal
1. Eliminate the eye-straining 4-stud `WildHunterLegoStuds` checkerboard across both the Lobby (`WildHunterLobbyMap` + Pen Plots) and all B1F–B15F Dungeons by routing every walkable ground, path, arena, dirt, and wall surface through a pure biome-aware surface resolver (`LegoTerrainRules.resolveSurfaceMaterial`) that applies clean native Roblox PBR materials (`Grass`, `LeafyGrass`, `Cobblestone`, `Limestone`, `Sand`, `Sandstone`, `Basalt`, `Slate`, `Snow`, `Glacier`, `WoodPlanks`) while automatically upgrading to custom `MaterialService` `WH_*` `MaterialVariant`s whenever authored.
2. Wire all normalized Batch 1–3 3D environment prefabs in `ServerStorage.Prefabs.Environment` into live runtime and Lobby generation: all 5 biome bridges (`Env_Bridge_Zone1_Timber`..`Env_Bridge_Zone5_CrystalArch`), all 5 biome boss gates (`Env_BossColosseumGate` + `Env_BossGate_Zone2_Mire`..`Env_BossGate_Zone5_Frost`), `Env_DungeonWarpGate`, `Env_GymBannerPost` (with biome-coordinated cloth tint), and `Env_BrazierPillar`.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/LegoTerrainRules.luau`
- `src/ReplicatedStorage/Core/LegoMaterialUtil.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`
- `scripts/studio/build_lego_lobby.luau`
- `tests/unit/LegoTerrainRules.spec.luau`

### Out of Scope (Do NOT touch)
- `src/ReplicatedStorage/Shared/Table/*.xlsx` or `.txt` (no Excel/table schema edits; use existing `FloorMatVariant` and `BridgeStyle` columns from `TASK-130`).
- `src/StarterPlayer/StarterPlayerScripts/Client/*` (client lighting/HUD unchanged).
- `src/ServerScriptService/Server/Core/PlayerStore.luau` or any DataStore/save schema.
- `scripts/studio/normalize_env_prefabs.luau` (already synced with Batch 1–3).
- `docs/HANDOFF.md` and `docs/Dungeon_Art_Production_Master.xlsx`.
- Combat/boss AI, hitboxes, or telegraph elevation rules (`WALK_SURFACE_Y = originY` must remain strictly flat and unchanged).

## 3. Specification & Data Contracts

### 3.1 Pure Rules (`src/ReplicatedStorage/Shared/Rules/LegoTerrainRules.luau`)
Keep ALL existing constants (`LEGO_STUD_MATERIAL_VARIANT`, `CARTOON_WATER_MATERIAL_VARIANT`, `DEFAULT_STUD_TILE_STUDS`, `DEFAULT_WATER_TILE_STUDS`) and existing exported functions (`getLobbyLegoSpec`, etc.) intact so existing tests never break.

Add the following exported types and pure functions (zero Roblox globals):

```luau
export type SurfaceRole = "Ground" | "Path" | "Arena" | "Wall" | "Dirt"

export type SurfaceMaterialSpec = {
	baseMaterial: string, -- Roblox Enum.Material name, e.g. "Grass", "Cobblestone", "Basalt"
	materialVariant: string?, -- Optional MaterialService MaterialVariant name (e.g. "WH_ForestGrass")
}

export type ArenaLandmarkKind = "GymBanner" | "BrazierPillar"

export type ArenaLandmarkPlacement = {
	kind: ArenaLandmarkKind,
	x: number,
	y: number,
	z: number,
	yawRad: number,
}

function LegoTerrainRules.resolveSurfaceMaterial(
	floorMatVariant: string?,
	role: SurfaceRole
): SurfaceMaterialSpec

function LegoTerrainRules.resolveBridgePrefabName(
	biomeId: string?,
	bridgeStyle: string?
): string

function LegoTerrainRules.resolveBossGatePrefabName(
	biomeId: string?
): string

function LegoTerrainRules.resolveBannerClothColor(
	biomeId: string?
): RgbColor

function LegoTerrainRules.computeArenaLandmarkPlacements(
	layout: DungeonLayoutRules.FloorLayout
): { ArenaLandmarkPlacement }
```

#### Exact Mapping Rules
1. **`resolveSurfaceMaterial(floorMatVariant, role)`**:
   - NEVER return `"WildHunterLegoStuds"` as `materialVariant`.
   - When `role == "Ground"` and `floorMatVariant` is a non-empty string starting with `"WH_"`, pass `materialVariant = floorMatVariant` so custom Studio `MaterialVariant`s (when authored in `MaterialService`) auto-activate; for `"Lobby"`, pass `materialVariant = "WH_LobbyGrass"` for `"Ground"`, `"WH_LobbyPlaza"` for `"Arena"`, `"WH_LobbyPath"` for `"Path"`, `"WH_LobbyDirt"` for `"Dirt"`, and `nil` for `"Wall"`.
   - Exact `baseMaterial` lookup by `floorMatVariant` (trim whitespace; default/unknown behaves like `"WH_ForestGrass"`):
     - `"Lobby"`: `Ground = "Grass"`, `Path = "Cobblestone"`, `Arena = "Limestone"`, `Dirt = "WoodPlanks"`, `Wall = "Limestone"`
     - `"WH_ForestGrass"`: `Ground = "Grass"`, `Path = "Sand"`, `Arena = "Sandstone"`, `Dirt = "Ground"`, `Wall = "Limestone"`
     - `"WH_DeepForest"`: `Ground = "LeafyGrass"`, `Path = "Cobblestone"`, `Arena = "Sandstone"`, `Dirt = "Ground"`, `Wall = "Limestone"`
     - `"WH_MireMoss"`: `Ground = "LeafyGrass"`, `Path = "Cobblestone"`, `Arena = "Slate"`, `Dirt = "Mud"`, `Wall = "Rock"`
     - `"WH_JungleRuins"`: `Ground = "Ground"`, `Path = "Cobblestone"`, `Arena = "Slate"`, `Dirt = "Mud"`, `Wall = "Cobblestone"`
     - `"WH_CanyonSand"`: `Ground = "Sand"`, `Path = "Sandstone"`, `Arena = "Sandstone"`, `Dirt = "Sand"`, `Wall = "Sandstone"`
     - `"WH_GoldSandstone"`: `Ground = "Sandstone"`, `Path = "Limestone"`, `Arena = "Limestone"`, `Dirt = "Sand"`, `Wall = "Sandstone"`
     - `"WH_BasaltTile"`: `Ground = "Basalt"`, `Path = "Slate"`, `Arena = "Basalt"`, `Dirt = "Basalt"`, `Wall = "Basalt"`
     - `"WH_VolcanicCracks"`: `Ground = "Basalt"`, `Path = "Slate"`, `Arena = "Slate"`, `Dirt = "Basalt"`, `Wall = "Rock"`
     - `"WH_SnowStuds"`: `Ground = "Snow"`, `Path = "Limestone"`, `Arena = "Glacier"`, `Dirt = "Snow"`, `Wall = "Glacier"`
     - `"WH_RoyalIceTile"`: `Ground = "Glacier"`, `Path = "Ice"`, `Arena = "Snow"`, `Dirt = "Snow"`, `Wall = "Glacier"`
   - For non-`"Ground"` dungeon roles (`Path`, `Arena`, `Wall`, `Dirt`), set `materialVariant = nil` (or optional role-specific variant `floorMatVariant .. "_" .. role` if desired — keeping `nil` for non-Ground dungeon roles is cleaner and guarantees zero unexpected fallback mismatch). Let's lock it strictly:
     - `"Lobby"`: `Ground -> "WH_LobbyGrass"`, `Path -> "WH_LobbyPath"`, `Arena -> "WH_LobbyPlaza"`, `Dirt -> "WH_LobbyDirt"`, `Wall -> nil`
     - Dungeon (`WH_*`): `Ground -> trimmedFloorMatVariant`, all other roles (`Path`/`Arena`/`Wall`/`Dirt`) -> `nil`.
   - Unknown/nil `role` safely defaults to `"Ground"`.

2. **`resolveBridgePrefabName(biomeId, bridgeStyle)`**:
   - Check normalized `bridgeStyle` (case-insensitive substring match) first so B3F (`ForestCavern` + `MossStoneBridge`) gets its transitional mossy bridge:
     - Contains `"moss"`, `"sunken"`, `"vine"`, or `"rotted"` -> `"Env_Bridge_Zone2_MossStone"`
     - Contains `"rope"`, `"sandstone"`, `"canyon"`, or `"golden"` -> `"Env_Bridge_Zone3_RopeSandstone"`
     - Contains `"iron"`, `"obsidian"`, or `"bone"` -> `"Env_Bridge_Zone4_IronChain"`
     - Contains `"ice"`, `"crystal"`, or `"royal"` -> `"Env_Bridge_Zone5_CrystalArch"`
     - Contains `"timber"` or `"bamboo"` -> `"Env_Bridge_Zone1_Timber"`
   - If `bridgeStyle` is nil/empty/unmatched, resolve by `biomeId`:
     - `"MossyMire"` -> `"Env_Bridge_Zone2_MossStone"`
     - `"SunlitCanyon"` -> `"Env_Bridge_Zone3_RopeSandstone"`
     - `"VolcanicDepths"` -> `"Env_Bridge_Zone4_IronChain"`
     - `"FrostAbyss"` -> `"Env_Bridge_Zone5_CrystalArch"`
     - Default / `"ForestCavern"` / `"Lobby"` -> `"Env_Bridge_Zone1_Timber"`

3. **`resolveBossGatePrefabName(biomeId)`**:
   - `"MossyMire"` -> `"Env_BossGate_Zone2_Mire"`
   - `"SunlitCanyon"` -> `"Env_BossGate_Zone3_Canyon"`
   - `"VolcanicDepths"` -> `"Env_BossGate_Zone4_Volcanic"`
   - `"FrostAbyss"` -> `"Env_BossGate_Zone5_Frost"`
   - Default / `"ForestCavern"` / `"Lobby"` / nil -> `"Env_BossColosseumGate"`

4. **`resolveBannerClothColor(biomeId)`**:
   - `"MossyMire"` -> `{ r = 34, g = 168, b = 126 }`
   - `"SunlitCanyon"` -> `{ r = 204, g = 44, b = 52 }`
   - `"VolcanicDepths"` -> `{ r = 224, g = 88, b = 24 }`
   - `"FrostAbyss"` -> `{ r = 34, g = 96, b = 212 }`
   - Default / `"ForestCavern"` / `"Lobby"` / nil -> `{ r = 235, g = 46, b = 64 }`

5. **`computeArenaLandmarkPlacements(layout)`**:
   - Deterministic placements on `y = layout.originY`:
     - **Brazier Pillars (`"BrazierPillar"`)**: For each `doorway` in `layout.bossDoorways`, place 2 braziers flanking the outside of the gate pillars at `outwardOffset = 7.5` studs outward from `doorway.center` and `lateralOffset = ±15.5` studs perpendicular to the outward normal (guarantees clear `>= 15` stud distance from doorway center so players and boss gates never collide or clip), facing outward (`yawRad = math.atan2(-outwardX, -outwardZ)` so local `-Z` faces outward).
     - **Arena Rim Banners (`"GymBanner"`)**: Place 4 banners inside/along the Boss Arena perimeter at radius `r = math.max(14, layout.bossArenaRadius - 5.5)` at angles `{ math.pi * 0.25, math.pi * 0.75, -math.pi * 0.42, -math.pi * 0.58 }` (strictly avoiding the South/West/East doorways at `0.5π`, `π`, `0` and the `GymRack` angles at `-0.28π`, `-0.72π`), facing toward the arena center (`yawRad = math.atan2(dx, dz)` so local `-Z` faces center).
     - **Start Plaza Banners (`"GymBanner"`)**: If `layout.dungeonEntrance` exists and `layout.sizeStuds >= 300` (non-tutorial 3-lane dungeons), place 2 banners flanking the Start Plaza at `(entrance.x - 16, originY, entrance.z - 12)` and `(entrance.x + 16, originY, entrance.z - 12)` facing south toward incoming players (`yawRad = math.pi`).
   - All coordinates and angles must be finite numbers.

---

### 3.2 Material Helper (`src/ReplicatedStorage/Core/LegoMaterialUtil.luau`)
Add:
```luau
function LegoMaterialUtil.applyBiomeSurface(
	part: BasePart,
	spec: LegoTerrainRules.SurfaceMaterialSpec
)
```
Behavior:
1. Call existing `clearLegacyTextures(part)`.
2. Resolve `Enum.Material` safely from `spec.baseMaterial` (via `(Enum.Material :: any)[spec.baseMaterial]`, fallback `Enum.Material.SmoothPlastic`).
3. Set `part.Material = baseMat`, `part.TopSurface = Enum.SurfaceType.Smooth`, `part.BottomSurface = Enum.SurfaceType.Smooth`, `part.Transparency = 0`.
4. Check if `spec.materialVariant` is a non-empty string AND `MaterialService:FindFirstChild(spec.materialVariant)` is a `MaterialVariant` whose `BaseMaterial == baseMat`:
   - If YES: `part.MaterialVariant = spec.materialVariant`
   - If NO: `part.MaterialVariant = ""` (clean native Roblox PBR surface — NEVER falls back to `Studs` or `WildHunterLegoStuds`).

Keep `ensureVariants`, `applyLegoStuds`, and `applyCartoonWater` intact.

---

### 3.3 Dungeon Runtime Adapter (`src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`)
1. **Extend `IslandPalette`**:
   - Add `biome: string` (from `EnvironmentRules.resolveBiomeId(layout.floor)`) and `floorMatVariant: string` (from `cfg and cfg.floorMatVariant` if non-empty, else `"WH_ForestGrass"`).
   - Keep `palette.floor`, `palette.path`, `palette.wall`, `palette.water`, `palette.mountain` color resolution unchanged.
2. **Biome Surface Application**:
   - Add helper `Present.applySurface(part: BasePart, palette: IslandPalette, role: LegoTerrainRules.SurfaceRole)` calling `LegoMaterialUtil.applyBiomeSurface(part, LegoTerrainRules.resolveSurfaceMaterial(palette.floorMatVariant, role))`.
   - Update `Present.brick(...)` to apply `Present.applySurface(part, palette, "Wall")` instead of looping `Present.tileFace(..., palette.studs)`.
   - Update `Present.buildLegoIsland(...)`:
     - Walkable `map.rects` plates: `Present.applySurface(plate, palette, if island then "Ground" else "Path")`.
     - `BossArenaPlate` (both `Circle` and `Octagon`/`SquareCourt`): `Present.applySurface(arena, palette, "Arena")`.
   - Update `Present.buildTutorialLegoMap(...)`:
     - `TutorialGrass`: `Present.applySurface(grass, palette, "Ground")`.
     - `BossArenaPlate`: `Present.applySurface(arena, palette, "Arena")`.
     - `SouthApproach` & `TutorialSpawnPad`: `Present.applySurface(part, palette, "Path")`.
   - Keep `Present.buildCoast` water tiles using `Neon` lava (`VolcanicDepths`) or `Present.tileFace(tile, Enum.NormalId.Top, palette.waves, true)` (for `FrostAbyss`, keep `palette.waves` or `Enum.Material.Ice` with `MaterialVariant = ""` — keep `WildHunterCartoonWater` tinted `palette.water` for non-volcanic so water ripple visuals stay consistent).
3. **5 Biome Bridges**:
   - In `Present.buildLegoIsland`, resolve bridge prefab via:
     ```luau
     local prefabName = LegoTerrainRules.resolveBridgePrefabName(palette.biome, bridgeStyle)
     if not Present.environmentSource(prefabName) then
         prefabName = "Env_Bridge_Zone1_Timber"
     end
     ```
4. **5 Biome Boss Gates**:
   - Update `Present.buildBossGates(visual: FloorVisual, tutorial: boolean, scenery: Model, biomeId: string?)`:
     - Compute `gatePrefabName = if tutorial then "Env_BossColosseumGate" else LegoTerrainRules.resolveBossGatePrefabName(biomeId)`.
     - Try `Present.environmentSource(gatePrefabName)` -> clone, `PivotTo(CFrame.lookAt(center, center + outward))`, parent to `scenery`; if `nil`, fallback to `landmarkModel("Prop_BossEntranceGate", CFrame.lookAt(center, center + outward), scenery)`.
     - Preserve naming: `gate.Name = if doorway.id ~= "South" then ("Prop_BossEntranceGate_" .. doorway.id) else "Prop_BossEntranceGate"`.
     - Preserve `BossGateStatus` billboard attachment on the South gate (`if doorway.id == "South" and not tutorial`).
   - Update call site of `Present.buildBossGates` in `buildFloor` to pass `palette.biome`.
5. **Warp Gate (`Env_DungeonWarpGate`)**:
   - In `buildZoneLandmarks`, try `Present.environmentSource("Env_DungeonWarpGate")` first: if found, clone, set `Name = "Prop_DungeonWarpGate"`, `PivotTo(warpPivot)`, parent to `parent`; otherwise fallback to `landmarkModel("Prop_DungeonWarpGate", warpPivot, parent)`. Keep `WarpArrivalSign` billboard and `Prompt_ReturnLobby` ProximityPrompt attached to `firstBasePart(warpGate)`.
6. **Banner Posts (`Env_GymBannerPost`) & Brazier Pillars (`Env_BrazierPillar`)**:
   - In `Present.placeEnvironment`, if `name == "Env_GymBannerPost"`, recolor any descendant `MeshPart` named `"GymBanner_01_Cloth"` using `LegoTerrainRules.resolveBannerClothColor(palette.biome)`.
   - Add `Present.placeArenaLandmarks(model: Model, layout: DungeonLayoutRules.FloorLayout, palette: IslandPalette)` iterating `LegoTerrainRules.computeArenaLandmarkPlacements(layout)` and placing `"Env_GymBannerPost"` (for `"GymBanner"`) or `"Env_BrazierPillar"` (for `"BrazierPillar"`).
   - Call `Present.placeArenaLandmarks(scenery, layout, palette)` in both `Present.buildLegoIsland` and `Present.buildTutorialLegoMap` (gracefully no-ops if a prefab is absent).

---

### 3.4 Lobby Surfaces & Studio Builder (`LobbyWhiteboxAdapter.luau` + `scripts/studio/build_lego_lobby.luau`)
1. **`src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`**:
   - Update `applyLegoWalkSurface(part: BasePart, _textureId: string)` to call:
     ```luau
     LegoMaterialUtil.applyBiomeSurface(part, LegoTerrainRules.resolveSurfaceMaterial("Lobby", "Dirt"))
     ```
     (Removes checkerboard from `PlotGround` and `DummyDirtPad` while preserving `Anchored = true`, `CanCollide = true`, `CanQuery = true` and warm golden dirt/wood-plank look.)
2. **`scripts/studio/build_lego_lobby.luau`**:
   - Replace checkerboard `surface(part)` calls on non-water parts with `LegoMaterialUtil.applyBiomeSurface(part, rules.resolveSurfaceMaterial("Lobby", role))`:
     - `buildGrass`: role `"Ground"`, bright sunlit grass color `Color3.fromRGB(88, 198, 72)`
     - `buildPlaza`:
       - `CenterPlaza` cylinder: role `"Arena"`, warm sunlit plaza stone `Color3.fromRGB(214, 210, 200)`
       - Add 2 thin concentric decorative stone accent trim rings (non-Z-fighting: `PlazaInnerRing` radius `36`, thickness `0.06` at `topY = spec.accentTopY + 0.03`, and `PlazaOuterRim` radius `76.2` at `topY = spec.accentTopY - 0.04` forming a crisp stone border ring around the 75-stud plaza) using role `"Path"` (`Cobblestone`, `Color3.fromRGB(186, 180, 168)`), `CanCollide = false`, `CanQuery = false`.
       - Place `Env_GymBannerPost` (12 posts evenly spaced around `r = 71` between the 12 radial paths, `angle = (i - 0.5) * 2π / 12`, facing inward toward `(0, 0, 0)`) and `Env_BrazierPillar` (6 pillars at `r = 69`, every 2nd radial gap) when present in `ServerStorage.Prefabs.Environment`.
     - `buildPaths`: role `"Path"` (`Cobblestone`, `Color3.fromRGB(198, 192, 180)`).
     - `buildSide` (`brick`): role `"Wall"` (`Limestone`).
     - `buildWater`: keep `LegoMaterialUtil.applyCartoonWater(tile, WATER_TEXTURE_ID)`.

---

## 4. Edge Cases
1. `floorMatVariant` is `nil`, `""`, or an unknown string -> falls back cleanly to `"WH_ForestGrass"` PBR mapping (`Grass` / `Sand` / `Sandstone` / `Limestone`), never crashes and never returns `"WildHunterLegoStuds"`.
2. `MaterialService` does NOT yet contain a custom `WH_*` `MaterialVariant` -> `applyBiomeSurface` leaves `part.MaterialVariant = ""` so Roblox renders the clean native PBR `BaseMaterial` with zero warnings or errors.
3. Missing 3D prefab in `ServerStorage.Prefabs.Environment` -> Bridges fallback to `Env_Bridge_Zone1_Timber`, Boss Gates fallback to `Prop_BossEntranceGate`, Warp Gate falls back to `Prop_DungeonWarpGate` whitebox arch, Banners/Braziers gracefully skip.
4. `computeArenaLandmarkPlacements` must keep all Brazier Pillars at least `12` studs away from each doorway center (`doorway.center`) and all Banners away from `GymRack` placements so player traversal and boss combat remain 100% unobstructed.
5. `LegoTerrainRules.luau` must remain 100% pure Luau (zero `game`, `workspace`, `Enum`, `Color3`, `CFrame`, or `Vector3` references).

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/LegoTerrainRules.spec.luau` tests:
  - `resolveSurfaceMaterial` for `"Lobby"`, all 10 `DungeonDataSheet` `FloorMatVariant` values, all 5 `SurfaceRole` values, and nil/unknown fallback (asserting `materialVariant ~= "WildHunterLegoStuds"` everywhere).
  - `resolveBridgePrefabName` for all 15 floors' `(biomeId, bridgeStyle)` combinations and nil/unknown fallback.
  - `resolveBossGatePrefabName` for all 5 biomes + `"Lobby"` + nil/unknown.
  - `resolveBannerClothColor` for all 5 biomes + `"Lobby"` (valid 0–255 RGB).
  - `computeArenaLandmarkPlacements` returns non-empty `"BrazierPillar"` and `"GymBanner"` placements with finite coordinates, doorway clearance `>= 12` studs, and non-overlap with `computeArenaGymRackPlacements`.
- [ ] All existing tests in `tests/` remain green (no regression in `getLobbyLegoSpec`, `DEFAULT_STUD_TILE_STUDS`, `LEGO_STUD_MATERIAL_VARIANT`, or part-budget checks).
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
- [ ] Zero Roblox engine globals inside `src/ReplicatedStorage/Shared/Rules/LegoTerrainRules.luau`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`** *(default; also works directly in local Codex)*
```text
Read docs/tasks/TASK-132.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter LegoTerrainRules -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0. Report changed files and test summary concisely.
```
