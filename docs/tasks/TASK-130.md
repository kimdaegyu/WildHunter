# TASK-130: Expand DungeonDataSheet & Pure Rules for 9 3-Lane Variants and 3 Boss Arena Silhouettes

- **Owner**: Cursor or Codex (Implementation) / Antigravity (Spec & Review)
- **Recommended Model**: **`Cursor Grok 4.7 High`** *(1순위 — 모든 수식·타입·엣지 케이스가 명시된 순수 Luau + Excel + Lune 테스트 티켓으로 토큰 가성비 최적)*
- **Alternative / Fallback Model**: **`Codex GPT-6.3 Astra`** *(2순위 — Cursor 토큰을 아끼거나 `Grok 4.7 High`가 1회 실패 시 바로 대체 가능; 다각형 기하·`openpyxl` 엑셀 갱신·`verify.ps1` 자율 루프에 적합)*
- **Escalation (`Cursor Claude Sonnet 5.5`)**: **불필요** *(DataStore 동시성·멀티액터 런타임 어댑터 변경 없음)*
- **Status**: DONE *(Implemented by Codex GPT-6.3 Astra & reviewed — `PASS 743/743 (82 files, 701ms)` / `VERIFY OK`)*
- **Pillar**: HackAndSlash | BossAction | Infra

## 1. Goal (1-2 sentences)
Extend `DungeonDataSheet.xlsx` with per-floor visual/topology metadata (`ArenaShape`, `BridgeStyle`, `LightingTier`, `FloorMatVariant`) and implement pure-Luau rules for 4 new connected 3-lane `LayoutVariant`s (`SteppingIsles`, `SunkenCourtyard`, `ZigZagCauseway`, `RingSanctuary`) and 3 Boss Arena silhouettes (`Circle`, `Octagon`, `SquareCourt`) while strictly preserving flat walk planes (`originY`), 100% Start-to-3-Gate connectivity, and the `<= 240` part budget.

## 2. Scope & Files
### Modify
- `src/ReplicatedStorage/Shared/Table/DungeonDataSheet.xlsx` *(add 4 columns + update `LayoutVariant` across B1F–B15F; then run `scripts/sync-content.ps1 -TablesOnly` to regenerate `DungeonDataSheet.txt`)*
- `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau`
- `src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules.luau`
- `src/ReplicatedStorage/Shared/Rules/LegoTerrainRules.luau`
- `tests/unit/DungeonTableLoader.spec.luau`
- `tests/unit/DungeonLayoutRules.spec.luau`
- `tests/unit/LegoTerrainRules.spec.luau`

### Out of Scope (Do NOT touch)
- `DungeonRuntimeAdapter.luau`, `EnvironmentController.client.luau`, `LobbyWhiteboxAdapter.luau`, or any Studio MCP scene building *(runtime 3D bridge/arena/MaterialVariant rendering will be wired in `TASK-131` so live Studio visuals remain 100% unbroken)*.
- `DataConfig.luau`, `MonsterDataSheet.xlsx`, `WildHunter.csv`, `docs/HANDOFF.md`, or `scripts/verify.ps1`.
- Never hand-edit `src/ReplicatedStorage/Shared/Table/DungeonDataSheet.txt` — edit `DungeonDataSheet.xlsx` and run `scripts/sync-content.ps1 -TablesOnly`.

## 3. Reference (Optional — KDS Reuse)
- Stage 1–15 master lineup source: `docs/Dungeon_Art_Production_Master.xlsx` (`01_Stage_Lineup` sheet) and `docs/DUNGEON_ART_BIBLE.md` Section 3.

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Table/DungeonDataSheet.xlsx`
Append 4 new columns right after `LayoutVariant` (`ArenaShape`, `BridgeStyle`, `LightingTier`, `FloorMatVariant`) and set `LayoutVariant` + the 4 columns for Floors `1`–`15` to match `docs/Dungeon_Art_Production_Master.xlsx`:

| Floor | `LayoutVariant` | `ArenaShape` | `BridgeStyle` | `LightingTier` | `FloorMatVariant` |
| :---: | :--- | :--- | :--- | :---: | :--- |
| 1 | `Classic` | `Circle` | `TimberBridge` | `1` | `WH_ForestGrass` |
| 2 | `NarrowCenter` | `Circle` | `BambooBridge` | `2` | `WH_ForestGrass` |
| 3 | `WideCenter` | `Octagon` | `MossStoneBridge` | `3` | `WH_DeepForest` |
| 4 | `TwinBridge` | `Circle` | `RottedPlankBridge` | `1` | `WH_MireMoss` |
| 5 | `SteppingIsles` | `SquareCourt` | `SunkenStoneBridge` | `2` | `WH_MireMoss` |
| 6 | `RingSanctuary` | `Octagon` | `VineStoneBridge` | `3` | `WH_JungleRuins` |
| 7 | `ZigZagCauseway` | `Circle` | `RopeCanyonBridge` | `1` | `WH_CanyonSand` |
| 8 | `SunkenCourtyard` | `SquareCourt` | `SandstoneArchBridge` | `2` | `WH_CanyonSand` |
| 9 | `TwinBridge` | `Octagon` | `GoldenColosseumBridge` | `3` | `WH_GoldSandstone` |
| 10 | `PinchedGate` | `Octagon` | `IronChainBridge` | `1` | `WH_BasaltTile` |
| 11 | `ZigZagCauseway` | `SquareCourt` | `ObsidianForgeBridge` | `2` | `WH_BasaltTile` |
| 12 | `RingSanctuary` | `Circle` | `BoneChainBridge` | `3` | `WH_VolcanicCracks` |
| 13 | `SteppingIsles` | `Circle` | `IcePlankBridge` | `1` | `WH_SnowStuds` |
| 14 | `SunkenCourtyard` | `SquareCourt` | `CrystalArchBridge` | `2` | `WH_SnowStuds` |
| 15 | `PinchedGate` | `Octagon` | `RoyalCrystalBridge` | `3` | `WH_RoyalIceTile` |

*(Do NOT modify any existing columns `Floor`..`MountainColorHex`.)*

### 4.2 `src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules.luau`
Keep 100% pure `--!strict` Luau (zero Roblox globals).

- **New Types & Exports**:
  ```luau
  export type ArenaShapeId = "Circle" | "Octagon" | "SquareCourt"

  -- Add optional field to LayoutOptions:
  export type LayoutOptions = {
  	bossArenaDiameter: number?,
  	portalToBossDist: number?,
  	arenaShape: ArenaShapeId?,
  }

  -- Add resolved field to FloorLayout (always populated, defaults to "Circle"):
  --   bossArenaShape: ArenaShapeId,

  function DungeonLayoutRules.normalizeArenaShape(raw: string?): ArenaShapeId
  ```
- **`normalizeArenaShape(raw)`**: trims whitespace; returns `"Circle"`, `"Octagon"`, or `"SquareCourt"` on exact match; falls back to `"Circle"` for `nil`, empty, or unknown values.
- **`computeFloorLayout(floor, originY, sizeStuds, options)`**: sets `bossArenaShape = DungeonLayoutRules.normalizeArenaShape(if options then options.arenaShape else nil)`. Keep `bossDoorways` (`South` at `angle = pi/2`, `West` at `pi`, `East` at `0`, all at distance `radius` from `bossArenaCenter`) unchanged — all 3 shapes share exact apothem `radius` so all 3 doorways sit flush on the South, West, and East faces!
- **`isInsideBossArena(x, z, layout)`** (using `inner = layout.bossArenaRadius - ARENA_INNER_MARGIN`, `dx = x - center.x`, `dz = z - center.z`):
  - `"Circle"` (or `nil`): `dx * dx + dz * dz <= inner * inner` *(unchanged)*
  - `"SquareCourt"`: `math.abs(dx) <= inner and math.abs(dz) <= inner`
  - `"Octagon"` (regular flat-sided octagon with apothem `inner`):
    ```luau
    local INV_SQRT2 = 0.7071067811865476
    return math.abs(dx) <= inner
        and math.abs(dz) <= inner
        and (math.abs(dx) + math.abs(dz)) * INV_SQRT2 <= inner
    ```
- **`computeArenaPerimeterSegments(layout, segmentCount, wallHeight)`**:
  - When `layout.bossArenaShape == "Circle"` (or `nil`): keep existing circular arc algorithm untouched.
  - When `"SquareCourt"` (4 cardinal edges at apothem `radius`, corner half-extent `s = radius`) or `"Octagon"` (8 edges at apothem `radius`, half-edge length `s = radius * (math.sqrt(2) - 1)`):
    - Emit straight `"Wall"` segments along each polygon edge with `angleRad` equal to that edge's outward normal angle (`0`, `pi/2`, `pi`, `3*pi/2`, plus `pi/4`, `3*pi/4`, `5*pi/4`, `7*pi/4` for Octagon) and `sizeZ = ARENA_WALL_THICKNESS`, `sizeY = height`.
    - On the 3 cardinal edges hosting `South`, `West`, and `East` doorways (`door.widthStuds`, default `16`): split the edge around the doorway center into two wall segments (leaving an exact `door.widthStuds` clear opening) and emit the matching `"Door"` segment (`ArenaDoor_South`, `ArenaDoor_West`, `ArenaDoor_East`, `sizeX = width + ARENA_DOOR_LIP`, `sizeZ = ARENA_DOOR_THICKNESS`).
    - Sort segments by `angleRad` and number wall segments sequentially `ArenaWall_01..ArenaWall_NN`.
    - Edge case: if `radius <= 0` or non-finite, return `{}`. If a doorway width >= edge length, omit the zero-length wall halves and still emit the `"Door"` segment cleanly.

### 4.3 `src/ReplicatedStorage/Shared/Rules/LegoTerrainRules.luau`
Keep 100% pure `--!strict` Luau with sibling dual-import preserved.

- **Expand `LayoutVariantId`**:
  ```luau
  export type LayoutVariantId =
  	"Classic"
  	| "NarrowCenter"
  	| "WideCenter"
  	| "TwinBridge"
  	| "PinchedGate"
  	| "SteppingIsles"
  	| "SunkenCourtyard"
  	| "ZigZagCauseway"
  	| "RingSanctuary"
  ```
- **Add `bossArenaShape: DungeonLayoutRules.ArenaShapeId?` to `DungeonWalkableMap`** (populated from `layout.bossArenaShape` via `DungeonLayoutRules.normalizeArenaShape`, defaulting to `"Circle"`).
- **4 New Connected 3-Lane Topology Implementations inside `computeDungeonWalkableMap`**:
  All 4 variants MUST keep:
  - Identical `StartPlaza` (`x ∈ [-32, 32]`, `z ∈ [portalZ - 30, portalZ + 22]`)
  - Continuous walkable overlap (zero water gaps) along all 3 routes: `StartPlaza -> Center -> South Gate`, `StartPlaza -> StartWestBridge -> Left -> BossWestBridge -> West Gate`, `StartPlaza -> StartEastBridge -> Right -> BossEastBridge -> East Gate`
  - Inner canal gap `>= CANAL_MIN (22)` between Center and Left/Right flanks
  - `estimateDungeonInstanceParts(map) <= DUNGEON_PART_BUDGET (240)`
  1. **`SteppingIsles`** (`centerHalf = 48`, `sideInner = 100`):
     - Center split into 3 stepped rectangles along Z (overlapping/linked by 2 centered bridges `x ∈ [-18, 18]` spanning the Z seams so Center stays 100% walkable).
     - Left & Right each split into 3 stepped flank islands (`South`, `Mid`, `North` along `laneMinZ..laneMaxZ`, `x ∈ [±sideInner, ±222]`) separated by 18-stud water gaps and connected by 2 bridges (`width = 28` centered along X in each flank, overlapping ±2 studs into adjacent islands).
  2. **`SunkenCourtyard`** (`centerHalf = 70`, `sideInner = 114`):
     - Wide grand center courtyard (`[-70, 70]`) with narrower outer rampart corridors (`[-222, -114]` and `[114, 222]`) and standard connected Start/Boss bridges (`BRIDGE_HALF_Z = 16`).
  3. **`ZigZagCauseway`** (`centerHalf = 46`, `sideInner = 98`):
     - Straight brisk Center lane (`[-46, 46]`).
     - Left & Right each built from 3 staggered overlapping rectangles along Z: South outer (`[-222, -116]`), Mid shifted inward (`[-198, -98]`), North outer (`[-222, -116]`) — mirrored for Right — with `>= 16` stud Z overlap and `>= 80` stud X overlap so every turn is wide, connected, and walkable.
  4. **`RingSanctuary`** (`centerHalf = 52`, `sideInner = 104`):
     - Center has a central sanctuary bay (`CenterSouth` `[-48, 48]`, `CenterSanctuaryHub` `[-64, 64]` around mid-Z, `CenterNorth` `[-48, 48]`, overlapping cleanly in Z), flanked by sweeping Left & Right corridors (`[-222, -104]` and `[104, 222]`) plus Start/Boss bridges.
- **Shape-Aware Arena Containment, Clamping & Border Walls**:
  - Update `arenaContains(map, x, z, margin)` to evaluate `"Circle"`, `"Octagon"`, and `"SquareCourt"` identically to `DungeonLayoutRules.isInsideBossArena` (with `inner = map.bossArenaRadius - margin`).
  - Update `clampToWalkable(x, z, map, margin)` so clamping to the Boss Arena respects `"SquareCourt"` (`math.clamp(dx, -r, r)`, `math.clamp(dz, -r, r)`) and `"Octagon"` (project onto apothem `r` along cardinal & 45° axes) as well as `"Circle"`.
  - Update `computeSteppedBorderWalls(map)` so arena perimeter edges follow the 4 edges (`SquareCourt`), 8 edges (`Octagon`), or 20 circle samples (`Circle`).

### 4.4 `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau`
- Import `DungeonLayoutRules` using the mandatory dual-import pattern (`if rulesFolder then require(rulesFolder.DungeonLayoutRules) else loadModule("../Rules/DungeonLayoutRules")`).
- Extend `FloorConfig`:
  ```luau
  arenaShape: DungeonLayoutRules.ArenaShapeId,
  bridgeStyle: string,
  lightingTier: number,
  floorMatVariant: string,
  ```
- Parsing defaults & edge cases:
  - `arenaShape`: `DungeonLayoutRules.normalizeArenaShape(readText(row, "ArenaShape"))` (defaults to `"Circle"`).
  - `bridgeStyle`: trimmed `readText(row, "BridgeStyle")`, defaults to `"TimberBridge"`.
  - `lightingTier`: `math.clamp(math.floor(readNumber(row, "LightingTier") or 1), 1, 3)`.
  - `floorMatVariant`: trimmed `readText(row, "FloorMatVariant")`, defaults to `LegoTerrainRules.LEGO_STUD_MATERIAL_VARIANT`.
- Existing unit tests that omit these 4 columns in synthetic rows MUST continue passing with defaults.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `DungeonDataSheet.xlsx` synced cleanly via `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` (zero drift in `verify.ps1`).
- [ ] `tests/unit/DungeonTableLoader.spec.luau`: verifies `arenaShape`, `bridgeStyle`, `lightingTier` (including clamp `<1`/`>3`/`NaN` -> `1..3`), `floorMatVariant`, and backward-compatible defaults when columns are missing; loads real `DungeonDataSheet.txt` verifying all 15 floors.
- [ ] `tests/unit/DungeonLayoutRules.spec.luau`: verifies `normalizeArenaShape`, `isInsideBossArena` for `Circle`, `Octagon` (corner outside, cardinal & 45° inside, `NaN` false), and `SquareCourt` (corner `(inner, inner)` inside, `(inner+1, 0)` outside), plus `computeArenaPerimeterSegments` emitting 3 doorway gaps (`South`, `West`, `East`) and zero wall-door overlap for all 3 shapes.
- [ ] `tests/unit/LegoTerrainRules.spec.luau`: verifies all 9 `LayoutVariantId`s (`normalizeLayoutVariant`), confirms for EVERY variant that StartPlaza, Center/Left/Right lane samples (`DungeonLayoutRules.sampleLanePoint`), all bridges, and South/West/East Boss doorways are walkable (`isWalkablePoint == true`), inner canals are unwalkable, `estimateDungeonInstanceParts(map) <= 240`, and `arenaContains`/`clampToWalkable` work for `Octagon` & `SquareCourt`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content-check + all `lune` tests).
- [ ] Zero Roblox engine globals inside `DungeonTableLoader.luau`, `DungeonLayoutRules.luau`, and `LegoTerrainRules.luau`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Cursor Grok 4.7 High`** *(1순위 추천; 또는 **`Codex GPT-6.3 Astra`** 에서도 그대로 실행 가능)*
```text
Read docs/tasks/TASK-130.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md.
After editing DungeonDataSheet.xlsx, run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Dungeon -SkipContentCheck` and `-Filter LegoTerrainRules -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0. Report changed files and test summary concisely.
```
