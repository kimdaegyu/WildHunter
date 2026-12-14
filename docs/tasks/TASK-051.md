# TASK-051: Lobby Mixed Stone, Dirt, and LeafyGrass Floor

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE
- **Pillar**: Infra / Idle

## 1. Goal (1-2 sentences)
Paint the 1F lobby Smooth Terrain as a flat mix of stone paths, dirt yards, and leafy grass, with `Terrain.Decoration` forced off. Lawn and dirt tints follow the sunlit colors of the reference field screenshot.

## 2. Scope & Files
### Modify
- `src/ReplicatedStorage/Shared/Rules/EnvironmentRules.luau`
- `tests/unit/EnvironmentRules.spec.luau`
- `scripts/studio/generate_flat_terrain.luau`

### Out of Scope (Do NOT touch)
- Dungeon biome material names (`ForestCavern` stays `Grass` / `Ground` / `Rock`, and the other four biomes stay as in TASK-050).
- `LobbyWhiteboxAdapter.luau`, `DungeonRuntimeAdapter.luau`, `TerrainFloorProbe.luau`, `EnvironmentController.client.luau`.
- Excel, localization, `default.project.json`, `docs/GDD.md`, `docs/ARCHITECTURE.md`.
- Waterfalls, cliffs, props, pen meshes, and the carved rune ring. The central stone area is a Cobblestone terrain disc, not a mesh.

## 3. Specification & Data Contracts
Add a pure lobby paint contract. No Roblox globals.

```luau
export type LobbyFloorPaint = {
	decorationEnabled: boolean,
	lawnMaterial: string,
	stoneMaterial: string,
	dirtMaterial: string,
	plazaRadius: number,
	pathWidth: number,
	dummyPadRadius: number,
	lawnColor: ColorRgb,
	dirtColor: ColorRgb,
	stoneColor: ColorRgb,
}

EnvironmentRules.LOBBY_FLOOR_PAINT: LobbyFloorPaint
EnvironmentRules.getLobbyFloorPaint(): LobbyFloorPaint -- defensive copy
EnvironmentRules.lobbyPenYardSize(penInnerHalfSize: number?, plotSideLength: number?): number
```

`LOBBY_FLOOR_PAINT` values:
- `decorationEnabled = false` (no 3D grass blades).
- `lawnMaterial = "LeafyGrass"` (leaf texture stands in for decoration).
- `stoneMaterial = "Cobblestone"` (central disc and the 12 radial paths).
- `dirtMaterial = "Ground"` (pen interior and training-dummy pads).
- `plazaRadius = 44`, `pathWidth = 12`, `dummyPadRadius = 10`.
- Colors are the reference screenshot's sunlit samples, scaled just enough to keep the same hue as a terrain tint:
  - Lawn sample `(32, 144, 44)` → `lawnColor = {37, 166, 51}`.
  - Dirt sample `(131, 93, 75)` → `dirtColor = {151, 107, 86}`.
  - Stone (not in the photo; cool gray so it separates from the dirt) → `stoneColor = {128, 132, 138}`.

Lobby atmosphere `terrainMaterials` becomes `{ primary = "LeafyGrass", path = "Cobblestone", arena = "Ground", accent = "Rock" }`. Other biomes stay unchanged.

`lobbyPenYardSize`:
- Finite `penInnerHalfSize > 0` → `penInnerHalfSize * 2`.
- Else finite `plotSideLength > 0` → `math.max(8, plotSideLength - 6)` (matches `side/2 - 3` inner half, doubled).
- Else `38`.

`getLobbyFloorPaint` returns a new table and new color tables. Mutating the result must not change the next call.

Studio generator (`generate_flat_terrain.luau`), lobby only:
1. Read `getLobbyFloorPaint()` when `EnvironmentRules` is available; otherwise use the same literals.
2. Set `Workspace.Terrain.Decoration` from `decorationEnabled` (false).
3. Apply `lawnColor` / `dirtColor` / `stoneColor` onto `LeafyGrass` / `Ground` / `Cobblestone` when stylized colors are enabled. `Ground` and `LeafyGrass` are place-wide tints, so B1 `Ground` paths pick up the same dirt brown.
4. Paint order on the Y=0 slab: LeafyGrass fill, Cobblestone radial paths from the origin to each plot center, Cobblestone plaza cylinder, Ground pen square (`lobbyPenYardSize`, `CFrame.lookAt` toward the origin so it matches the pen), Ground dummy pad.

## 4. Acceptance Criteria (Automated Tests Only)
- [x] `EnvironmentRules.spec.luau` locks the lobby paint contract, yard-size edges (`19 → 38`, `nil, 44 → 38`, `nil, nil → 38`, `0 / NaN → 38`), and a defensive copy.
- [x] Lobby preset materials are `LeafyGrass` / `Cobblestone` / `Ground`. Forest and deeper biomes stay on their existing assertions.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.
- [x] Zero Roblox engine globals inside `Shared/Rules/`.

## 5. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-051.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 6. Result
- `EnvironmentRules.LOBBY_FLOOR_PAINT`: decoration off, `LeafyGrass` / `Cobblestone` / `Ground`, tints `(37, 166, 51)`, `(128, 132, 138)`, `(151, 107, 86)`.
- `generate_flat_terrain.luau` paints the lawn, stone spokes and plaza, then dirt pen yards and dummy pads.
- `verify.ps1`: `PASS 475/475 (67 files)`.
