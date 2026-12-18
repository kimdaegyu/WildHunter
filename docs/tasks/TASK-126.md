# TASK-126: 3D Low-Poly Environment Prefab Integration, 360° Stepped Lego Walls, Horizon Water & Cartoon Lighting Overhaul

- **Owner**: Cursor (Implementation + Roblox Studio MCP Build & Visual Review) / Antigravity (Blender 3D Assets + Spec)
- **Recommended Cursor Model**: `Claude Sonnet 5.5` *(escalation justified: visual quality overhaul + Roblox Studio MCP prefab normalization & `screen_capture` self-review after `Grok 4.7 High` produced raw placeholder wedges in `TASK-123~125`)*
- **Status**: TODO
- **Pillar**: Idle | HackAndSlash | BossAction | Infra

## 1. Goal (1-2 sentences)
Integrate the 9 Blender-authored low-poly `.glb` environment models already imported into `ServerStorage/Prefabs/Environment/` (`LowPoly_MountainRing_500/200`, `Env_BossColosseumGate`, `Env_PortalAltar`, `Env_LegoLanternPost`, `Env_PineTree_A/B`, `Env_BoulderCluster_A/B`) across the 1F Lobby, B1F–B15F Dungeons, and 200×200 Tutorial Arena, while fixing all visual flaws from the `TASK-123~125` screenshots (stud scale `8→4`, `2200×2200` horizon water, missing outer coastline Lego walls + lanterns, Boss Arena stonework, and cartoon Atmosphere/Bloom/ColorCorrection lighting) without breaking the `WALK_SURFACE_Y = originY` anti-sinking contract.

## 2. Scope & Files
### Create / Modify
- `scripts/studio/normalize_env_prefabs.luau` *(new Studio MCP script: auto-identify & rename the 9 imported `"Scene"` Models in `ServerStorage/Prefabs/Environment/`, auto-normalize 1:1 stud scale & bottom-center pivots, set `Neon`+`PointLight` on rune/fire/lantern meshes, strip flat `SurfaceAppearance` so runtime biome `MeshPart.Color` tinting works, and mirror `MountainRing_500/200` & `Prop_BossEntranceGate`)*
- `scripts/studio/build_lego_lobby.luau` *(update: replace `WedgePart` mountains with `LowPoly_MountainRing_500`, add `2200×2200` cartoon water moat, stepped Lego perimeter walls + `Env_LegoLanternPost` + `Env_PineTree_A/B` + `Env_BoulderCluster_A/B`, stud scale `4`, thicker `0.4`-stud `CenterPlaza` & `RadialPath` at `Top Y = 0.0` so they stay razor-sharp at high altitude)*
- `src/ReplicatedStorage/Shared/Rules/LegoTerrainRules.luau` *(change `DEFAULT_STUD_TILE_STUDS = 4`, `DUNGEON_WATER_PLANE_SIZE = 2200`, fix `computeSteppedBorderWalls` so ALL water-facing edges `priority <= 4` emit visible stepped Lego walls, add pure `computeWallLanternPositions` and `computeDungeonPropPlacements`)*
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau` *(mount `Env_PortalAltar` around `Lobby_DungeonPortal`; upgrade `DummyDirtPad` to 3-tone stepped Lego dirt plate at `Top Y = 0.0` with `StudsPerTile = 4`)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(upgrade `buildLegoIsland`, `buildTutorialLegoMap`, and `buildBarrier`: 2-course Lego walls with stud textures + occasional moss bricks, `Env_LegoLanternPost` along walls, biome-tinted `Env_PineTree_A/B` & `Env_BoulderCluster_A/B` on island edges, sculpted Lego/stone Boss Arena walls with battlements, `Env_BossColosseumGate` at Boss doorways, subtle floor rune pads instead of giant solid neon blocks, and biome recoloring of `LowPoly_MountainRing_500/200` child `MeshPart`s)*
- `src/StarterPlayer/StarterPlayerScripts/Client/EnvironmentController.client.luau` *(add subtle stylized `BloomEffect` + `ColorCorrectionEffect` for crisp cartoon vibrancy & glowing lanterns/portals, respecting `reducedVfx`)*
- `tests/unit/LegoTerrainRules.spec.luau` *(update & expand tests for stud scale `4`, `2200` water size, full-perimeter walls, lantern positions, and safe non-blocking prop placements)*

### Out of Scope (Do NOT touch)
- `DataConfig.luau`, `TutorialRules.luau`, `FieldMobDomain.luau` combat/drop formulas, `BossCombatFSM.luau`, UI HUD controllers, `WildHunter.csv`, or Excel `.xlsx` schemas.
- Do NOT break `WALK_SURFACE_Y = originY` grounding (`Accent Top Y = originY`, `Grass/Island Top Y = originY - 0.08` or `-0.10`, `CanCollide = true, CanQuery = true` on all walkable floors).

## 3. Specification & Data Contracts

### 3.1 Studio MCP Prefab Normalization (`scripts/studio/normalize_env_prefabs.luau`)
The user imported all 9 Blender `.glb` files into `ServerStorage/Prefabs/Environment/`, where Roblox named each root `Model` `"Scene"` containing child `*_Node` Models with `MeshPart`s inside. Run this idempotent script via Studio MCP `execute_luau` FIRST:

1. **Auto-Identification & Renaming** (works on `"Scene"` or already-renamed models):
   - Has descendant named `Gate_Stone_Node` or `Gate_Stone` → rename root to **`Env_BossColosseumGate`** (target X span = `33.8` studs)
   - Has descendant named `Altar_Stone_Node` or `Altar_Stone` → rename root to **`Env_PortalAltar`** (target X span = `46.0` studs)
   - Has descendant named `Lantern_Glow_Node` or `Lantern_Glow` → rename root to **`Env_LegoLanternPost`** (target Y height = `9.6` studs)
   - Has descendant named `Hills_Ring_Node` or `Hills_Ring` (2 models):
     - Sort both by bounding box X span ascending:
       - Smaller → **`LowPoly_MountainRing_200`** (target X span = `552` studs)
       - Larger → **`LowPoly_MountainRing_500`** (target X span = `1172` studs)
   - Has descendant named `Canopy_Node` or `Canopy` (2 models):
     - Sort by bounding box Y height ascending:
       - Shorter → **`Env_PineTree_A`** (target Y height = `16.0` studs)
       - Taller → **`Env_PineTree_B`** (target Y height = `21.5` studs)
   - Has descendant named `Rocks_Node` or `Rocks` (2 models):
     - Sort by bounding box Y height ascending:
       - Shorter → **`Env_BoulderCluster_A`** (target Y height = `5.5` studs)
       - Taller → **`Env_BoulderCluster_B`** (target Y height = `9.0` studs)
2. **Exact 1:1 Scale & Bottom-Center Pivot Normalization**:
   - Compute `cf, size = model:GetBoundingBox()`.
   - Compute `scaleFactor = targetSpan / currentSpan`; if `math.abs(scaleFactor - 1) > 0.03`, call `model:ScaleTo(model:GetScale() * scaleFactor)`.
   - Re-read `cf, size = model:GetBoundingBox()`:
     - For props (`Gate`, `Altar`, `Lantern`, `PineTree`, `BoulderCluster`): set `model.WorldPivot = CFrame.new(cf.Position.X, cf.Position.Y - size.Y * 0.5, cf.Position.Z)` (exact ground-flush bottom-center pivot!).
     - For `LowPoly_MountainRing_500` & `200`: align so the `Hills_Ring` inner shoreline sits cleanly around `Y = 0` with bottom skirt dipping to `Y ≈ -26` (`WorldPivot = CFrame.new(cf.Position.X, minY + 26.0, cf.Position.Z)` for 500 and `minY + 26.0` for 200 — verify via `Hills_Ring` bounding box so shoreline is right at `Y = -2 .. +2`!).
3. **Material, Glow & Biome-Tint Prep** (on every `MeshPart` descendant):
   - Set `Anchored = true`, `CanCollide = false`, `CanQuery = false`, `CanTouch = false`.
   - On `LowPoly_MountainRing_*`: set `CastShadow = false` for fast 60FPS rendering.
   - Strip any blank `SurfaceAppearance` (where `ColorMap == ""` or Blender default) and clear `TextureID = ""` so **`MeshPart.Color` works natively for per-floor biome tinting**!
   - Match by ancestor/part name (case-insensitive substring):
     - `Hills_Ring`: `Color = (98, 184, 128)`, `Material = SmoothPlastic`, attribute `MountainPartKind = "Hill"`
     - `Peaks_Rock`: `Color = (154, 178, 198)`, `Material = SmoothPlastic`, attribute `MountainPartKind = "Rock"`
     - `Peaks_Snow`: `Color = (238, 246, 255)`, `Material = SmoothPlastic`, attribute `MountainPartKind = "Snow"`
     - `Slope_Rocks`: `Color = (138, 152, 166)`, `Material = SmoothPlastic`, attribute `MountainPartKind = "Boulder"`
     - `Slope_Trunks` / `Trunk`: `Color = (122, 82, 54)`, `Material = SmoothPlastic`, attribute `MountainPartKind = "Trunk"`
     - `Slope_Canopies` / `Canopy`: `Color = (54, 144, 108)`, `Material = SmoothPlastic`, attribute `MountainPartKind = "Canopy"`
     - `Gate_Stone` / `Altar_Stone` / `Post_Base`: `Color = (162, 170, 182)`, `Material = SmoothPlastic`
     - `Gate_DarkTrim` / `Altar_DarkTrim` / `Post_Iron`: `Color = (70, 78, 94)`, `Material = Slate` (or `Metal` on `Post_Iron`)
     - `Gate_GoldAccent` / `Altar_GoldTrim`: `Color = (238, 190, 72)`, `Material = Metal`
     - `Gate_RuneGlow`: `Color = (255, 124, 42)`, **`Material = Neon`**
     - `Gate_Embers`: `Color = (255, 198, 64)`, **`Material = Neon`** + `PointLight` (`Color = (255, 180, 70)`, `Brightness = 1.6`, `Range = 24`, `Shadows = false`)
     - `Altar_Runes`: `Color = (64, 228, 255)`, **`Material = Neon`** + `PointLight` (`Color = (64, 228, 255)`, `Brightness = 1.4`, `Range = 28`, `Shadows = false`)
     - `Lantern_Glow`: `Color = (255, 226, 104)`, **`Material = Neon`** + `PointLight` (`Color = (255, 214, 110)`, `Brightness = 1.5`, `Range = 22`, `Shadows = false`)
     - `Rocks` / `Moss` / `Post_Wood`: `SmoothPlastic` with crisp stylized colors.
4. **Canonical Mirrors for Existing Runtime Lookups**:
   - Clone normalized `LowPoly_MountainRing_500` → `ServerStorage/Prefabs/Maps/MountainRing_500` (replacing old WedgePart version).
   - Clone normalized `LowPoly_MountainRing_200` → `ServerStorage/Prefabs/Maps/MountainRing_200` (replacing old WedgePart version).
   - Clone normalized `Env_BossColosseumGate` → `ServerStorage/Prefabs/Prop_BossEntranceGate` (replacing whitebox gate!).

### 3.2 Pure Lego Wall, Stud Scale & Prop Placement Rules (`LegoTerrainRules.luau`)
Update constants & add pure functions (zero Roblox globals):
```luau
LegoTerrainRules.DEFAULT_STUD_TILE_STUDS = 4       -- 2x2 texture -> crisp 2x2-stud Lego tiles matching 목표지형1.png!
LegoTerrainRules.DUNGEON_WATER_PLANE_SIZE = 2200   -- seamless horizon past MountainRing_500 (zero sky-void edges!)

export type LanternSpot = {
	x: number,
	y: number,
	z: number,
	yawRad: number,
}

export type PropPlacement = {
	kind: "PineTreeA" | "PineTreeB" | "BoulderA" | "BoulderB",
	x: number,
	y: number,
	z: number,
	yawRad: number,
	scale: number,
}

function LegoTerrainRules.computeWallLanternPositions(
	walls: { LegoWallBlock },
	spacingStuds: number?,
	maxCount: number?
): { LanternSpot }

function LegoTerrainRules.computeDungeonPropPlacements(
	layout: DungeonLayoutRules.FloorLayout,
	map: DungeonWalkableMap
): { PropPlacement }
```
- **FIX `computeSteppedBorderWalls(map)`**:
  - Remove the `if run.priority > 2` skip! Emit visible stepped Lego wall blocks along **ALL water-facing edges of every island (`LeftLane`, `RightLane`, `CenterLane`, `StartPlaza`, `Bridge`)** so outer coastlines have full Lego stone walls just like `목표지형3.png`!
  - Use `piece = math.min(18, remain)` (longer continuous lower wall runs with crenellation merlon cap accents) and raise `VISIBLE_CAP` to `180` so **every edge** is covered cleanly within budget.
- **`computeWallLanternPositions`**: samples visible wall blocks spaced `>= spacingStuds` (default `38` studs) apart, capped at `maxCount` (default `22`), returning top-of-wall `(x, originY + 3.2, z, yawRad)`.
- **`computeDungeonPropPlacements`**: deterministically places `16–24` decorative trees & boulders strictly **near the outer perimeter margins** of `LeftLane` (`x ∈ [-214, -198]`), `RightLane` (`x ∈ [+198, +214]`), and top corners (`z ∈ [-208, -184]`), strictly verifying:
  - `isWalkablePoint(x, z, map, 4.0) == true`
  - NOT inside `BossArena` (`dist > bossArenaRadius + 10`)
  - NOT inside `WarpSafeZone` or `BossEntranceZone`
  - Never blocks any bridge or lane center path!

### 3.3 Lobby & Dungeon Visual Assembly (`build_lego_lobby.luau`, `LobbyWhiteboxAdapter.luau`, `DungeonRuntimeAdapter.luau`)
1. **1F Lobby (`scripts/studio/build_lego_lobby.luau` + `LobbyWhiteboxAdapter.luau`)**:
   - **Stud scale = `4`** on Grass, Plaza, Radial Paths, `PlotGround`, and `DummyDirtPad`.
   - **Zero high-altitude Plaza flicker**: Set `GrassFloor` `Top Y = -0.10` (`thickness = 2.6`, bottom dips cleanly below water!), and `CenterPlaza` / `RadialPath_01..12` `Top Y = 0.0` (`thickness = 0.4`, `Center Y = -0.20`).
   - **Horizon Water + 3D Mountains**: Add `2200×2200` turquoise cartoon water plane at `Y = -2.2` (`CartoonWaterTextureId`, `StudsPerTile = 24`) and clone `ServerStorage/Prefabs/Environment/LowPoly_MountainRing_500` at `(0, 0, 0)` (removing all old `WedgePart` mountains!).
   - **Stepped Lego Perimeter Wall + Lanterns + Props**: Surround the `520×520` Lobby island edge with stepped Lego stone walls (`목표지형3.png` style: stud-textured stone blocks + occasional mossy green bricks + dark wood fence rail + `Env_LegoLanternPost` every ~44 studs) plus `Env_PineTree_A/B` and `Env_BoulderCluster_A/B` in the 4 outer grass corners outside the 12-plot ring (`r > 218`, strictly non-blocking).
   - **Lobby Portal Altar**: In `LobbyWhiteboxAdapter.buildPortal`, clone `ServerStorage/Prefabs/Environment/Env_PortalAltar` at `(0, groundY, 0)` (keep existing `PortalPit` glowing swirl inside the 16-stud ring and keep the existing prompt/interact logic untouched!).
   - **3-Tone Stepped `DummyDirtPad`** (`목표지형1.png`): Inside `Plot_XX`, style the Training Dummy dirt patch as 3 stacked/stepped blocky Lego layers (outer dark-brown rim `20×0.14×20`, mid tan `16×0.18×16`, inner light-sand `12×0.20×12`, all **`Top Y <= 0.0`** so zero sinking!).
2. **Dungeons B1F–B15F & 200×200 Tutorial (`DungeonRuntimeAdapter.luau`)**:
   - **Water Horizon**: `2200×2200` cartoon water plane (blends seamlessly into `MountainRing_500` / `MountainRing_200`!).
   - **Rich Lego Walls (`목표지형3.png`)**: Apply `LegoStudTextureId` (`StudsPerTile = 4`) to **Top + Front + Back + Left + Right** faces of every visible `LegoWall` Part; add a slightly taller stepped merlon cap block on every 2nd wall segment + subtle mossy green accent block (`Color3.fromRGB(76, 172, 72)`) on every 5th segment (in green biomes); place `Env_LegoLanternPost` at `computeWallLanternPositions`!
   - **Biome Recoloring of `LowPoly_MountainRing_500` / `200`**:
     - Tint `MountainPartKind == "Hill"` with `mountainColor` (`MountainColorHex`), `"Canopy"` with slightly darkened `mountainColor`, `"Rock"` / `"Boulder"` with blended `wallColor` + `mountainColor`; in `VolcanicDepths` (`floor 10..12`), tint `"Snow"` to glowing dark magma amber (`#D95B26`) and `"Canopy"` to scorched charcoal-olive!
   - **Sculpted Boss Arena Perimeter (`buildBarrier`)**:
     - Lower `ARENA_WALL_HEIGHT` from `22` to `13` studs (with invisible `24`-stud safety extension above if needed) so the majestic alpine mountain skyline stays visible behind the boss!
     - Color Arena Walls with the floor's `wallColor` + `LegoStudTextureId` (`StudsPerTile = 4`) + stepped stone battlement caps on every 2nd segment instead of a plain black cylinder!
     - Ensure `Prop_BossEntranceGate` (`Env_BossColosseumGate`) sits cleanly centered at the South (and West/East) doorways facing outward, with `Bottom Y = originY`!
   - **Subtle Floor Pads**: Make `DungeonEntrancePad` and `BossEntranceGate` glow rings/frames thin & translucent (`Transparency = 0.45`, height `0.08`, `Top Y = originY + 0.04`) instead of solid neon slabs!
   - **Island Props**: Clone `Env_PineTree_A/B` and `Env_BoulderCluster_A/B` from `ServerStorage/Prefabs/Environment/` at `computeDungeonPropPlacements` (biome-tinted, `CanCollide = false, CanQuery = false`).

### 3.4 Cartoon Sky & Lighting Polish (`EnvironmentController.client.luau`)
- Ensure `WildHunterBloom` (`BloomEffect`, `Intensity = 0.32`, `Size = 18`, `Threshold = 1.15`, disabled when `reducedVfx == true`) and `WildHunterColorCorrection` (`ColorCorrectionEffect`, `Saturation = 0.14`, `Contrast = 0.06`, `Brightness = 0.02`) are created/managed cleanly under `Lighting` so lanterns, portal runes, boss gate braziers, and bright cartoon Lego colors pop like `목표지형2~3.png`!

## 4. Acceptance Criteria (Automated Tests + Studio MCP Visual Verification)
- [ ] All 9 models in `ServerStorage/Prefabs/Environment/` are normalized, properly named (`LowPoly_MountainRing_500`, `LowPoly_MountainRing_200`, `Env_BossColosseumGate`, `Env_PortalAltar`, `Env_LegoLanternPost`, `Env_PineTree_A/B`, `Env_BoulderCluster_A/B`), 1:1 stud scaled, and mirrored into `Maps/` & `Prop_BossEntranceGate`.
- [ ] `LegoTerrainRules.spec.luau` proves:
  - `DEFAULT_STUD_TILE_STUDS == 4`, `DUNGEON_WATER_PLANE_SIZE == 2200`.
  - All 4 outer edges of `LeftLane` & `RightLane` PLUS internal canals receive visible stepped Lego wall blocks AND paired 30-stud invisible safety barriers.
  - `computeWallLanternPositions` & `computeDungeonPropPlacements` return valid, non-blocking coordinates strictly inside walkable bounds and outside safe zones/arena.
- [ ] Studio MCP `screen_capture` verifies:
  1. 1F Lobby shows crisp `4`-stud Lego floor, visible `CenterPlaza` + `Env_PortalAltar`, stepped Lego perimeter walls + glowing lanterns, `2200×2200` turquoise water, and seamless 360° `LowPoly_MountainRing_500` (ZERO floating WedgeParts, ZERO sky void!).
  2. Dungeon / Tutorial preview confirms `Env_BossColosseumGate`, biome-tinted 360° mountain ring, full coastline Lego walls, and zero sinking on players/bosses/mobs.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content sync + `lune`).

## 5. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Claude Sonnet 5.5`**
```text
Read docs/tasks/TASK-126.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
1. First write and run scripts/studio/normalize_env_prefabs.luau via Roblox Studio MCP execute_luau to auto-rename, 1:1 scale-normalize, material/glow-configure, and mirror all 9 imported Blender .glb models in ServerStorage/Prefabs/Environment/. Print a verification summary of each model's final name and bounding size.
2. Implement LegoTerrainRules.luau, LobbyWhiteboxAdapter.luau, DungeonRuntimeAdapter.luau, EnvironmentController.client.luau, scripts/studio/build_lego_lobby.luau, and tests/unit/LegoTerrainRules.spec.luau.
3. Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
4. Execute scripts/studio/build_lego_lobby.luau via Roblox Studio MCP execute_luau, inspect the rebuilt Lobby (eye-level + aerial) via screen_capture to verify zero floating wedges, visible CenterPlaza + Env_PortalAltar, 360° LowPoly_MountainRing_500, and 2200x2200 horizon water, fix any visual defect spotted, and call save_place.
5. Re-run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
