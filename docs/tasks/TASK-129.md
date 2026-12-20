# TASK-129: Remove Legacy Smooth Terrain Code, Voxel Probes & Dead Floor Fallbacks

- **Owner**: Cursor (Implementation) / Antigravity or Codex (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(standard pure-logic + dead-code cleanup with exact symbol lists and adapter touchpoints specified below)*
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE *(Reviewed & verified on commit `db5eb7c` — `PASS 729/729 (82 files, 655ms)`)*
- **Pillar**: Infra

## 1. Goal (1-2 sentences)
Remove all legacy Smooth Terrain voxel generation, voxel floor probing, `Workspace.Terrain` raycast fallbacks, and dead non-Lego floor branches that were superseded by the Lego terrain architecture (`TASK-123`–`TASK-128`), keeping active atmosphere presets, Lego map checks, and telegraph elevation rules intact.

## 2. Scope & Files
### Delete
- `scripts/studio/generate_flat_terrain.luau` *(replaced by `scripts/studio/build_lego_lobby.luau` and runtime `LegoTerrainRules` islands)*

### Modify
- `src/ReplicatedStorage/Shared/Rules/EnvironmentRules.luau`
- `src/ServerScriptService/Server/Core/TerrainFloorProbe.luau`
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `tests/unit/EnvironmentRules.spec.luau`

### Out of Scope (Do NOT touch)
- `LegoTerrainRules.luau`, `LegoMaterialUtil.luau`, `scripts/studio/build_lego_lobby.luau`, `scripts/studio/build_mountain_rings.luau`, `scripts/studio/normalize_env_prefabs.luau`.
- `DungeonLayoutRules.luau` and `tests/unit/DungeonLayoutRules.spec.luau` (keep `computeBorderWalls` untouched).
- `EnvironmentController.client.luau` (still uses `EnvironmentRules.getAtmospherePreset` and `BiomeId` — must keep working with zero edits).
- `makeDisc` in `DungeonRuntimeAdapter.luau` (still used for Lego arena floors around lines 2013 & 2053).
- Any `.xlsx`, `WildHunter.csv`, `DataConfig.luau`, or Roblox Studio MCP actions.

## 3. Reference (Optional — KDS Reuse)
- N/A (WildHunter-specific terrain migration cleanup).

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Rules/EnvironmentRules.luau`
Keep `--!strict` and 100% pure Luau (zero Roblox globals).

- **KEEP these exact exported types, constants, and functions**:
  ```luau
  export type BiomeId = "Lobby" | "ForestCavern" | "MossyMire" | "SunlitCanyon" | "VolcanicDepths" | "FrostAbyss"
  export type ColorRgb = { r: number, g: number, b: number }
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
  }

  EnvironmentRules.DEFAULT_WORLD_SIZE = 500
  EnvironmentRules.LOBBY_FLOOR_LAYERS = {
  	plazaTopOffset = -0.04,
  	plazaThickness = 1.0,
  	plotGroundTopOffset = 0.0,
  	plotGroundThickness = 1.0,
  }
  EnvironmentRules.DUNGEON_FLOOR_LAYERS = {
  	telegraphBaseTopOffset = 0.12,
  	telegraphBaseThickness = 0.18,
  	telegraphFillTopOffset = 0.18,
  	telegraphFillThickness = 0.18,
  }

  function EnvironmentRules.computeSlabCenterY(originY: number, topOffset: number, thickness: number): number
  function EnvironmentRules.resolveTelegraphSurfaceY(floorY: number, raycastHitY: number?): number
  function EnvironmentRules.resolveBiomeId(activeFloor: number?): BiomeId
  function EnvironmentRules.getAtmospherePreset(activeFloor: number?): AtmospherePreset
  ```
- **REMOVE all Smooth Terrain legacy symbols**:
  - Types: `BiomeTerrainMaterials`, `TerrainSlabBox`, `FlatTerrainCap`, `LobbyFloorPaint`, `FlatFillLayer`, `DungeonTerrainKind`, `DungeonTerrainLayout`
  - Field `terrainMaterials` on `AtmospherePreset` + local helpers `materials`, `copyMaterials`, `inDisc`
  - Constants: `TERRAIN_VOXEL_SIZE`, `TERRAIN_SLAB_THICKNESS`, `TERRAIN_FILL_SINK`, `LOBBY_FLOOR_PAINT`, and dead legacy fields inside `DUNGEON_FLOOR_LAYERS` (`deckTopOffset`, `deckThickness`, `fieldHuntTopOffset`, `fieldHuntThickness`, `guidePathTopOffset`, `guidePathThickness`, `bossArenaTopOffset`, `bossArenaThickness`, `safePadTopOffset`, `safePadThickness`)
  - Functions: `computeTerrainSlabBox`, `computeTerrainFillBox`, `flatTerrainCap`, `flatFillLayers`, `dungeonTerrainKind`, `voxelOverlapsDisc`, `hasAuthoredTerrainFloor`, `getLobbyFloorPaint`, `lobbyPenYardSize`, `lobbyPenYardDimensions`, `borderMaterial`
- **Edge cases to preserve**:
  1. `computeSlabCenterY`: non-finite (`NaN`, `±math.huge`) `originY`/`topOffset`/`thickness` fall back to `0`; negative `thickness` clamps to `0`.
  2. `resolveTelegraphSurfaceY`: non-finite `floorY` falls back to `0`; `raycastHitY == nil`, non-finite, `< floor - 2`, or `> floor + 6` returns `floor`.
  3. `getAtmospherePreset`: returns a fresh defensive copy of `ambient`, `outdoorAmbient`, `color`, `decay` so mutating the return value never mutates internal presets.

### 4.2 `src/ServerScriptService/Server/Core/TerrainFloorProbe.luau`
- Remove all `Workspace.Terrain:ReadVoxels` sampling, `SAMPLE_POINTS`, `snapVoxel`, and the `EnvironmentRules` / `ReplicatedStorage` require.
- Keep both exported functions with identical signatures for authored Lego map detection only:
  - `TerrainFloorProbe.hasLegoLobbyMap(): boolean` → `Workspace:FindFirstChild("WildHunterLobbyMap") ~= nil`
  - `TerrainFloorProbe.hasFloorAt(originY: number): boolean` → returns `true` only if (`math.abs(safeOriginY) <= 1` and `WildHunterLobbyMap` exists) OR a child of `Workspace` / `WildHunterDungeons` has finite numeric attribute `AuthoredLegoFloorY` within `1` stud of `safeOriginY`; otherwise returns `false`. (Non-finite `originY` defaults to `0`.)

### 4.3 `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`
- Delete `alignPlotToTerrain(clone, groundY)` (no `Workspace.Terrain` raycasting).
- In `buildPlaza(folder, config, hasLegoMap)`: rename `hasTerrainFloor` parameter to `hasLegoMap`. Keep both branches intact (`hasLegoMap == true` builds the 4 invisible `DEFAULT_WORLD_SIZE` perimeter walls around `WildHunterLobbyMap`; `false` builds the blank-baseplate `Lobby_Plaza` cylinder fallback).
- In `placePlot(...)`: remove `hasTerrainFloor` parameter and the `alignPlotToTerrain` call. Always show `PlotGround` (`Transparency = 0, CanCollide = true, CanQuery = true`) and `DummyDirtPad` (`setPlotFloorVisible(dirtPad, true)`).
- In `ensureLobby()`: remove `local hasTerrainFloor = TerrainFloorProbe.hasFloorAt(...)` and `folder:SetAttribute("HasTerrainFloor", ...)`. Pass `hasLegoMap` to `buildPlaza(folder, config, hasLegoMap)` and keep `folder:SetAttribute("HasLegoLobbyMap", hasLegoMap)`.

### 4.4 `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- Remove unused `TerrainFloorProbe` require.
- In floor model creation (`buildFloorVisual` around lines 2131–2185):
  - Remove `local hasTerrainFloor = TerrainFloorProbe.hasFloorAt(layout.originY)` and `model:SetAttribute("HasTerrainFloor", hasTerrainFloor)`.
  - Keep `model:SetAttribute("HasLegoMap", true)`.
  - Delete the unreachable `if not hasLegoMap then ... end` block (legacy `Deck` + `borderMaterial` border walls).
- In `buildZoneLandmarks(visual)`:
  - Remove the `hasTerrainFloor: boolean` parameter (call site becomes `buildZoneLandmarks(visual)`).
  - Delete all 5 unreachable `if not hasTerrainFloor then ... end` blocks (`WarpSafePad`, `FieldHuntSlab`, `GuidePath`/`layLane`, `BossEntrancePad`, `BossArenaPlate`) and the now-unused `local layers = EnvironmentRules.DUNGEON_FLOOR_LAYERS` inside `buildZoneLandmarks`.
  - Keep `Prop_DungeonWarpGate`, `HuntPillar_01..04`, `BossInfoSign`, and `Present.buildBuffShrine(visual)` intact.
- In `readTelegraphSurfaceY` (around line 3285) and its call sites (around lines 3409, 4436):
  - Remove the dead `Workspace.Terrain` raycast branch. Return `EnvironmentRules.resolveTelegraphSurfaceY(floorY, nil)` directly (no `Workspace.Terrain` reference anywhere in `DungeonRuntimeAdapter.luau`).
  - Simplify `baseBossRootY` around line 4438 to `floorSurfaceY + 0.02 + visual.bossFootOffset` (keeping existing behavior when `hasLegoMap == true`).
- Clean up any local constants inside `DungeonRuntimeAdapter.luau` only if `selene` flags them as unused (do not delete anything still referenced).

### 4.5 `tests/unit/EnvironmentRules.spec.luau`
- Remove unit tests covering the deleted Smooth Terrain functions/constants/types (`computeTerrainSlabBox`, `computeTerrainFillBox`, `flatTerrainCap`, `flatFillLayers`, `dungeonTerrainKind`, `voxelOverlapsDisc`, `hasAuthoredTerrainFloor`, `getLobbyFloorPaint`, `lobbyPenYardSize`, `lobbyPenYardDimensions`, `borderMaterial`, `terrainMaterials` assertions, and deleted `DUNGEON_FLOOR_LAYERS` legacy keys).
- Keep and verify unit tests for:
  1. `DUNGEON_FLOOR_LAYERS` telegraph offsets (`telegraphFillTopOffset > telegraphBaseTopOffset > 0`), `LOBBY_FLOOR_LAYERS`, and `DEFAULT_WORLD_SIZE == 500`.
  2. `computeSlabCenterY` happy path + `NaN`/`math.huge`/negative thickness edge cases.
  3. `resolveTelegraphSurfaceY` happy path + `nil`/`NaN`/out-of-range fallback edge cases.
  4. `resolveBiomeId` across Lobby (`nil`, `0`, `-1`, `NaN`) and B1–B15 (`1..3`, `4..6`, `7..9`, `10..12`, `13..15`).
  5. `getAtmospherePreset` values and defensive copy guarantee (`ambient`, `outdoorAmbient`, `color`, `decay` mutation isolation).

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `scripts/studio/generate_flat_terrain.luau` is deleted.
- [ ] Zero references to `Workspace.Terrain` or `ReadVoxels` remain under `src/`.
- [ ] `tests/unit/EnvironmentRules.spec.luau` covers all remaining `EnvironmentRules` contracts and edge cases cleanly.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` with 0 warnings + content-check + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/EnvironmentRules.luau`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`** *(works directly in Cursor or local Codex)*
```text
Read docs/tasks/TASK-129.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter EnvironmentRules -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0. Report changed files and test summary concisely.
```
