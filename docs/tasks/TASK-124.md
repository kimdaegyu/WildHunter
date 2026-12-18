# TASK-124: Data-Driven B1F–B15F Lego Island Dungeons (`지형.png` + `목표지형1~3.png`), Per-Floor Palettes & Walkable Clamping

- **Owner**: Cursor (Implementation + Roblox Studio MCP Build) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: HackAndSlash | BossAction

## 1. Goal (1-2 sentences)
Convert all 15 dungeon floors (`B1F–B15F`) to the `지형.png` 3-lane island layout surrounded by stylized cartoon water (`목표지형3.png`), stepped Lego border walls, and low-poly outer mountains (`목표지형2.png`), driven by per-floor hex palettes and lane shape variants declared in `DungeonDataSheet.xlsx`. Enforce the single walk plane (`WALK_SURFACE_Y = originY`) and walkable-area clamping so players, bosses, and field mobs never sink underground, fall into water, or walk across canals.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Table/DungeonDataSheet.xlsx` + `src/ReplicatedStorage/Shared/Table/DungeonDataSheet.txt` *(add `FloorColorHex`, `PathAccentColorHex`, `WallColorHex`, `WaterColorHex`, `MountainColorHex`, `LayoutVariant` columns for all 15 floors via `scripts/sync-content.ps1 -TablesOnly`)*
- `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau` *(parse the 6 new columns into `FloorConfig` with safe biome defaults)*
- `src/ReplicatedStorage/Shared/Rules/LegoTerrainRules.luau` *(add pure `computeDungeonWalkableMap`, `isWalkablePoint`, `clampToWalkable`, `computeSteppedBorderWalls`, and 5 `LayoutVariant` presets matching `지형.png`)*
- `src/ReplicatedStorage/Shared/Rules/EnvironmentRules.luau` *(lower `DUNGEON_FLOOR_LAYERS.telegraphBaseTopOffset` to `0.12` and `telegraphFillTopOffset` to `0.18` so telegraphs sit flush on flat Lego floors)*
- `src/ServerScriptService/Server/Domain/FieldMobDomain.luau` *(validate & clamp mob spawn homes and movement against `LegoTerrainRules.isWalkablePoint` / `clampToWalkable` so mobs never spawn in or cross water canals)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(build data-driven Lego island floor + water plane + stepped Lego boundary walls + 30-stud invisible safety walls + recolored `MountainRing_500` clone; remove Terrain-only assumption in `readTelegraphSurfaceY` so Boss `bossRootY` and telegraphs sit exact at `originY`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau` *(move `PARK_Y` from `-5000` to `-20000` so Slot 10 at `Y = -5000` never collides with pooled mobs)*
- `scripts/studio/build_mountain_rings.luau` *(new Studio MCP script to clear remaining underground Smooth Terrain and author reusable `ServerStorage/Prefabs/Maps/MountainRing_500` and `MountainRing_200`)*
- `tests/unit/LegoTerrainRules.spec.luau`, `tests/unit/DungeonTableLoader.spec.luau`, `tests/unit/FieldMobDomain.spec.luau`, `tests/unit/EnvironmentRules.spec.luau`

### Out of Scope (Do NOT touch)
- 1F Lobby map (`Workspace/WildHunterLobbyMap`) and `LobbyWhiteboxAdapter.luau` (completed in `TASK-123`).
- First-join Tutorial flow and `DataConfig.luau` (handled in `TASK-125`).
- Boss AI patterns, combat damage formulas, UI, or `WildHunter.csv`.

## 3. Specification & Data Contracts

### 3.1 Per-Floor Palette & Variant Columns (`DungeonDataSheet.xlsx`)
Add 6 columns to all 15 rows (`Floor 1..15`) and run `scripts/sync-content.ps1 -TablesOnly`:

| Floors (Biome) | `FloorColorHex` | `PathAccentColorHex` | `WallColorHex` | `WaterColorHex` | `MountainColorHex` | `LayoutVariant` (per floor) |
|---|---|---|---|---|---|---|
| `1–3` (ForestCavern) | `#49BA4E` | `#C79B68` | `#A9B4C2` | `#38C6F4` | `#3EA654` | F1: `Classic`, F2: `NarrowCenter`, F3: `WideCenter` |
| `4–6` (MossyMire) | `#3E9958` | `#8F7A54` | `#84948C` | `#2AA89A` | `#2D6E4E` | F4: `TwinBridge`, F5: `PinchedGate`, F6: `Classic` |
| `7–9` (SunlitCanyon) | `#D9B468` | `#B87A4B` | `#B59876` | `#3AB4D8` | `#B86B43` | F7: `NarrowCenter`, F8: `WideCenter`, F9: `TwinBridge` |
| `10–12` (VolcanicDepths) | `#4A4348` | `#6E5852` | `#5C545E` | `#F06424` | `#4A3432` | F10: `PinchedGate`, F11: `Classic`, F12: `NarrowCenter` |
| `13–15` (FrostAbyss) | `#DCE8F5` | `#9EC2E0` | `#B2C6DB` | `#60B4F0` | `#8BAAC8` | F13: `WideCenter`, F14: `TwinBridge`, F15: `PinchedGate` |

In `DungeonTableLoader.FloorConfig`, add:
```luau
	floorColorHex: string,
	pathAccentColorHex: string,
	wallColorHex: string,
	waterColorHex: string,
	mountainColorHex: string,
	layoutVariant: string,
```
If any column is missing/blank in a test fixture, default cleanly to `Classic` and ForestCavern hex defaults so existing tests never break.

### 3.2 Pure `지형.png` Island Topology & 5 Shape Variants (`LegoTerrainRules.luau`)
Matches `지형.png` exact topology on the `500×500` deck (`X, Z ∈ [-250, +250]`, Boss Arena at `(0, arenaZ)` with `radius = layout.bossArenaRadius`, Start Portal at `(0, portalZ)`):

```luau
export type LayoutVariantId = "Classic" | "NarrowCenter" | "WideCenter" | "TwinBridge" | "PinchedGate"

export type Rect2D = {
	id: string,
	kind: "StartPlaza" | "CenterLane" | "LeftLane" | "RightLane" | "Bridge",
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
}

export type LegoWallBlock = {
	name: string,
	centerX: number,
	centerY: number,
	centerZ: number,
	sizeX: number,
	sizeY: number,
	sizeZ: number,
	isSafetyBarrier: boolean, -- true = invisible 30-stud blocker; false = visible stepped 3.2..5.2-stud Lego brick wall
}

export type DungeonWalkableMap = {
	originY: number,
	worldSize: number,
	variant: LayoutVariantId,
	rects: { Rect2D },
	bossArenaCenterX: number,
	bossArenaCenterZ: number,
	bossArenaRadius: number,
	waterLevelY: number,           -- originY - 2.2
	waterWalls: { LegoWallBlock }, -- stepped visible Lego brick segments + 30-stud invisible blockers along land/water edges
}

function LegoTerrainRules.normalizeLayoutVariant(raw: string?): LayoutVariantId
function LegoTerrainRules.computeDungeonWalkableMap(
	layout: DungeonLayoutRules.FloorLayout,
	variant: string?
): DungeonWalkableMap
function LegoTerrainRules.isWalkablePoint(x: number, z: number, map: DungeonWalkableMap, margin: number?): boolean
function LegoTerrainRules.clampToWalkable(x: number, z: number, map: DungeonWalkableMap, margin: number?): (number, number)
```

**Exact `지형.png` Geometry Contract (derived from `layout` so `DungeonLayoutRules` stays SSOT)**:
1. **`StartPlaza`** (gray square at bottom center): `minX = -32, maxX = +32, minZ = portalZ - 30, maxZ = portalZ + 22` (`z ∈ [180, 232]`). Has 3 open exits: North → CenterLane, West → LeftBottomBridge, East → RightBottomBridge.
2. **`CenterLane`** (between StartPlaza and Boss South Doorway):
   - Spans `minZ = arenaZ + radius - 4` (`~+12`, flush with Boss Arena South doorway) to `maxZ = portalZ - 26` (`~+184`, overlapping StartPlaza by 4 studs for seamless seam).
   - Half-width by variant:
     - `Classic`: `56` (`X ∈ [-56, +56]`)
     - `NarrowCenter`: `42` (`X ∈ [-42, +42]`)
     - `WideCenter`: `66` (`X ∈ [-66, +66]`)
     - `TwinBridge`: `52`
     - `PinchedGate`: `58` (with a narrower neck `±24` near `BossEntrance`)
3. **Internal Water Canals** (blue strips separating CenterLane from Left/Right lanes):
   - Canal width `>= 22` studs on both left & right sides of CenterLane so players clearly see the stylized blue water moat & stepped Lego walls separating the 3 lanes!
4. **`LeftLane` & `RightLane`** (two tall wide outer islands flanking the Boss Arena & CenterLane):
   - `LeftLane`: `minX = -222`, `maxX = -(centerHalfW + canalWidth)` (e.g., `-90` to `-104` depending on variant), `minZ = -216`, `maxZ = portalZ + 20` (`+230`).
   - `RightLane`: mirror symmetric (`minX = +(centerHalfW + canalWidth)`, `maxX = +222`, `minZ = -216`, `maxZ = +230`).
5. **4 Connectors / Bridges** (all `>= 20` studs wide so players & mobs never snag):
   - `StartWestBridge`: connects `StartPlaza` West exit (`X = -32`) to `LeftLane` bottom (`maxX`), `Z ∈ [portalZ - 14, portalZ + 14]`.
   - `StartEastBridge`: mirror on East (`+32` to `RightLane.minX`).
   - `BossWestBridge`: connects `LeftLane.maxX` to Boss Arena West doorway (`X = -radius + 4`), `Z ∈ [arenaZ - bridgeHalf, arenaZ + bridgeHalf]` (`bridgeHalf = 14`, shifted `±10` on `TwinBridge` while staying aligned with the West doorway!).
   - `BossEastBridge`: mirror on East into Boss Arena East doorway.
6. **Water Boundary Walls (`목표지형3.png`)**:
   - Along EVERY outer/canal edge of every island that faces water (skipping overlaps where two walkable rects or Boss Arena meet):
     - Emit visible **stepped Lego brick wall segments** (`width = 8..12` studs, `thickness = 2.6` studs, alternating deterministic heights `3.2 / 4.2 / 5.0` studs via `(segmentIndex * 7) % 3`, bottom seated into water at `originY - 2.5` so there is ZERO floating gap above water!).
     - Emit paired **invisible full-height safety barriers** (`isSafetyBarrier = true`, `sizeY = 30`, bottom at `originY`, `CanCollide = true`, **`CanQuery = true`**) so players cannot jump over the low Lego wall or `LeftShift`-dash into the water!
   - **Part Budget**: Keep total wall + floor + water + mountain parts per dungeon instance **<= 240 Parts** (group long straight invisible barriers into 1 single Part per edge; use 8–14 stud stepped visible brick runs).

### 3.3 Anti-Sinking Ground Contract & Mob Walkable Clamping
1. **Walk Surface Plane (`WALK_SURFACE_Y = originY`)**:
   - `StartPlaza`, `BossArenaPlate` (circular disc), and `Bridge` plates: **`Top Y = originY`** (`thickness = 0.2`, `Center Y = originY - 0.1`), tinted with `PathAccentColorHex` + 2×2 Lego stud `Texture`.
   - `CenterLane`, `LeftLane`, `RightLane` island slabs: **`Top Y = originY - 0.08`** (`thickness = 2.6`, `Center Y = originY - 1.38` so the slab sides dip cleanly below water level `originY - 2.2`!), tinted with `FloorColorHex` + 2×2 Lego stud `Texture`.
   - Every walkable floor Part MUST have `Anchored = true`, `CanCollide = true`, **`CanQuery = true`**.
   - **Water Plane**: Single `560 × 0.5 × 560` Part at `Y = originY - 2.45` (`Top Y = originY - 2.2`), `CanCollide = false`, `CanQuery = false`, `Material = Enum.Material.SmoothPlastic` (or `Neon` with `0.35` transparency for Volcanic lava `#F06424`), tinted with `WaterColorHex` + `CartoonWaterTextureId` (`StudsPerTileU/V = 24`).
2. **Boss & Telegraph Grounding (`DungeonRuntimeAdapter.luau` + `EnvironmentRules.luau`)**:
   - In `EnvironmentRules.DUNGEON_FLOOR_LAYERS`: set `telegraphBaseTopOffset = 0.12`, `telegraphFillTopOffset = 0.18` (and update `EnvironmentRules.spec.luau` assertions accordingly).
   - In `DungeonRuntimeAdapter.readTelegraphSurfaceY(floorY, x, z)`: when the active floor uses the Lego island map (`HasLegoMap == true`), return `floorY` directly (exact `originY` plane, zero Terrain dependency!). Thus `baseBossRootY = originY + 0.02 + bossFootOffset` and all standing/KO animations stay 100% ground-flush!
   - Do **NOT** spawn the old opaque 30-stud `BorderNorth/South/East/West` rock walls or legacy `Deck` when `HasLegoMap == true` (replaced by water moat + stepped Lego walls + invisible safety barriers + `MountainRing_500`).
3. **Field Mob Walkable Clamping (`FieldMobDomain.luau` + `FieldMobController.client.luau`)**:
   - Pass the floor's `DungeonWalkableMap` (computed from `LegoTerrainRules.computeDungeonWalkableMap(layout, floorCfg.layoutVariant)`) during `spawnSwarm` and `stepSwarm`:
     - Ensure every `LanePack` anchor and spawned mob `(homeX, homeZ)` passes `LegoTerrainRules.isWalkablePoint(x, z, walkableMap, 2.5)` (clamping via `clampToWalkable` if any jitter lands near a water canal!).
     - During chase/separation movement in `stepSwarm`, clamp `(nextX, nextZ)` via `clampToWalkable(..., 2.0)` so mobs NEVER walk across water canals!
   - Update `FieldMobController.client.luau` line 37: `local PARK_Y = -20000` (was `-5000`, which collided with Slot 10).

### 3.4 Reusable Outer Mountain Rings via Studio MCP (`scripts/studio/build_mountain_rings.luau`)
Write and execute once via Roblox Studio MCP (`execute_luau`):
1. Clear all remaining underground Smooth Terrain (`Workspace.Terrain:Clear()`) — both Lobby and Dungeons are now 100% Part-based!
2. Create `ServerStorage/Prefabs/Maps/MountainRing_500` (outer low-poly hills + rocky peaks + trees outside `[-260, +260]`, centered at `(0, 0, 0)` with `WorldPivot = CFrame.new(0, 0, 0)`, `<= 80` Parts, every Part `Anchored = true, CanCollide = false, CanQuery = false, CastShadow = false`, tagged with `MountainPartKind = "Hill" | "Rock" | "Tree"` so `DungeonRuntimeAdapter` cleanly tints `"Hill"` parts with `MountainColorHex` on clone!).
3. Also create `ServerStorage/Prefabs/Maps/MountainRing_200` (same style encircling `[-105, +105]` for `TASK-125`'s 200×200 Tutorial arena, `<= 60` Parts, `WorldPivot = CFrame.new(0, 0, 0)`).
4. Save place via `save_place`.

## 4. Acceptance Criteria (Automated Tests + Studio MCP Build)
- [x] `DungeonDataSheet.xlsx` & `.txt` contain valid hex colors and `LayoutVariant` for all 15 floors; `DungeonTableLoader.spec.luau` verifies parsing and fallback defaults.
- [x] `LegoTerrainRules.spec.luau` proves for all 5 `LayoutVariant` presets:
  - Start Plaza, Center/Left/Right lane waypoints, Boss Entrance, and Boss Arena are all strictly `isWalkablePoint == true`.
  - Points inside the Left/Right internal water canals and outer water moat are strictly `isWalkablePoint == false`.
  - `clampToWalkable` returns a valid walkable point for every water-canal coordinate.
  - Every visible water-edge wall has paired invisible `isSafetyBarrier` coverage and non-zero stepped height variation.
- [x] `FieldMobDomain.spec.luau` proves no spawned or chasing mob ever enters the water canals or outer moat.
- [x] `ServerStorage/Prefabs/Maps/MountainRing_500` and `MountainRing_200` exist in `WildHunter.rbxl` via Studio MCP and Smooth Terrain is cleared.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content sync + `lune`).

## 6. Result
`verify.ps1` `PASS 705/705 (81 files)`. Dungeon floors 1–15 carry the six palette columns and five layout variants. Island plates, canals, stepped walls, and mob clamps stay on the Lego walk plane; telegraph offsets are `0.12` / `0.18`. Studio place version `82` has Smooth Terrain cleared and `ServerStorage/Prefabs/Maps/MountainRing_500` (46 parts) plus `MountainRing_200` (32 parts). `DATA_SCHEMA.md` and `WildHunter.csv` were not updated.

## 5. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-124.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
1. Update DungeonDataSheet.xlsx (+ sync-content.ps1 -TablesOnly), DungeonTableLoader.luau, LegoTerrainRules.luau, EnvironmentRules.luau, FieldMobDomain.luau, DungeonRuntimeAdapter.luau, FieldMobController.client.luau, scripts/studio/build_mountain_rings.luau, and unit tests.
2. Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
3. Using Roblox Studio MCP: run scripts/studio/build_mountain_rings.luau via execute_luau to clear legacy Smooth Terrain and save MountainRing_500 + MountainRing_200 into ServerStorage/Prefabs/Maps, inspect briefly with screen_capture, and save_place.
4. Re-run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
