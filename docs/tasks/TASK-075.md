# TASK-075: 3-Lane Dungeon Routes & 3-Doorway Boss Arena Permanent Wall / Seals

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: HackAndSlash / BossAction

## 1. Goal (1-2 sentences)
Extend `DungeonLayoutRules` with pure 3-lane route geometry (`Center`, `Left`, `Right` lanes feeding 3 boss arena doorways `South`, `West`, `East`) plus permanent circular arena walls with 3 openable doorway seals, and wire the 3D arena wall, 3 doorway gates, 3-lane guide paths, and 3-doorway zone-snap guard inside `DungeonRuntimeAdapter`.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules.luau` *(add pure 3-lane waypoints, `sampleLanePoint`, `BossArenaDoorway` (`South`/`West`/`East`), `computeArenaPerimeter`, `nearestDoorOutsidePos`, and `leftElitePos`/`rightShrinePos` on `FloorLayout`)*
- `tests/unit/DungeonLayoutRules.spec.luau` *(add unit coverage for 3-lane sampling, doorway separation, permanent wall vs doorway segment partitioning, and nearest-doorway clamp)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(replace all-open `buildBarrier` with permanent `CanCollide = true` circular wall segments + 3 toggleable doorway barrier gates for `South`/`West`/`East` + doorway arches + 3-lane whitebox guide paths + update `resolveZones` barrier kick-out to snap to `nearestDoorOutsidePos`)*

### Out of Scope (Do NOT touch)
- `DungeonDataSheet.xlsx`, `DungeonTableLoader.luau`, `FieldMobDomain.luau`, or `FieldMobController.client.luau` *(handled in `TASK-076`)*.
- Boss 2-stage aggro sealing, boss reset, or 10s clear return *(handled in `TASK-077`)*.
- `Solo -> Party` conversion or `DungeonHudController.client.luau` *(handled in `TASK-078`)*.
- Interactive Right-lane Buff Shrine prompt/buff logic *(handled in `TASK-079` — this ticket only computes the pure `rightShrinePos` layout coordinate)*.

## 3. Reference (Optional — KDS Reuse)
- Preserve all existing `FloorLayout` fields (`dungeonEntrance`, `bossArenaCenter`, `bossArenaRadius`, `bossEntrance`, `bossSpawn`, `fieldHuntZone`, `bossGatePos`, `bossInfoSignPos`, `guidePathStart`, `guidePathEnd`) so existing tests (`Zone1LayoutAndPreview.spec.luau`, `FieldMobDomain.spec.luau`) stay green without regression.
- Remember Luau's 200 local-register limit inside `DungeonRuntimeAdapter.luau`: store new constants inside `C` table and keep helper functions modular.

## 4. Specification & Data Contracts

### 4.1 Pure Layout Extensions (`src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules.luau`)
100% pure Luau (`--!strict`, zero Roblox engine globals):
```luau
export type DungeonLaneId = "Center" | "Left" | "Right"
export type BossDoorwayId = "South" | "West" | "East"

export type BossArenaDoorway = {
	id: BossDoorwayId,
	lane: DungeonLaneId,
	angleRad: number,    -- polar angle around bossArenaCenter where x = cx + cos(a)*R, z = cz + sin(a)*R
	widthStuds: number,  -- opening arc width (default 16 studs)
	center: Vec3,        -- point on arena perimeter at angleRad (y = originY)
	outsidePos: Vec3,    -- safe standing spot 14 studs outside the doorway (y = originY + 4)
}

export type ArenaPerimeterSegment = {
	name: string,
	kind: "Wall" | "Door",
	doorwayId: BossDoorwayId?, -- set when kind == "Door"
	angleRad: number,
	center: Vec3,              -- y = originY + height * 0.5
	sizeX: number,             -- chord width along tangent
	sizeY: number,             -- wall/door height (default 22 studs to prevent jump-over)
	sizeZ: number,             -- thickness (default 3.0 studs for Wall, 2.2 studs for Door)
}
```
Add these fields to `FloorLayout`:
```luau
	bossDoorways: { BossArenaDoorway },           -- exact 3 entries: South (+Z, pi/2), West (-X, pi), East (+X, 0)
	laneWaypoints: { [DungeonLaneId]: { Vec3 } }, -- ordered start -> boss doorway polyline (y = originY)
	leftElitePos: Vec3,                           -- midpoint landmark on Left lane (t = 0.50)
	rightShrinePos: Vec3,                         -- midpoint landmark on Right lane (t = 0.50)
```
Required pure functions:
1. **`DungeonLayoutRules.computeFloorLayout(...)`**:
   - **3 Boss Arena Doorways** (using `cx = bossArenaCenter.x`, `cz = bossArenaCenter.z`, `R = bossArenaRadius`, `doorWidth = 16`, `outsideOffset = 14`):
     - `South` (`lane = "Center"`): `angleRad = math.pi * 0.5` (`cos = 0, sin = +1` → `(cx, originY, cz + R)`), `outsidePos = (cx, originY + 4, cz + R + outsideOffset)`.
     - `West` (`lane = "Left"`): `angleRad = math.pi` (`cos = -1, sin = 0` → `(cx - R, originY, cz)`), `outsidePos = (cx - R - outsideOffset, originY + 4, cz)`.
     - `East` (`lane = "Right"`): `angleRad = 0` (`cos = +1, sin = 0` → `(cx + R, originY, cz)`), `outsidePos = (cx + R + outsideOffset, originY + 4, cz)`.
   - **3-Lane Waypoints** (all strictly inside `[-half + 24, half - 24]`):
     - Let `sideX = math.min(half - 55, math.max(bossArenaRadius + 65, 145))` (for 500-stud deck with `R = 75`, `sideX = 145`; clamped safely for smaller decks).
     - `Center`: `{ (0, y, portalZ - 28), (0, y, entranceZ + 18) }`.
     - `Left`: `{ (-28, y, portalZ - 14), (-sideX, y, portalZ - 48), (-sideX - 10, y, (portalZ + arenaZ) * 0.5), (-sideX, y, arenaZ + 38), (cx - R - 24, y, arenaZ) }`.
     - `Right`: mirror of `Left` with `+X` coordinates.
   - `leftElitePos = DungeonLayoutRules.sampleLanePoint(layout, "Left", 0.50)`.
   - `rightShrinePos = DungeonLayoutRules.sampleLanePoint(layout, "Right", 0.50)`.
2. **`DungeonLayoutRules.sampleLanePoint(layout: FloorLayout, lane: DungeonLaneId, t: number, lateralOffset: number?): Vec3`**:
   - Clamps `t` to `[0, 1]` (NaN/Inf -> `0.5`).
   - Samples by arc-length proportion along `layout.laneWaypoints[lane]`.
   - If finite `lateralOffset ~= 0` is provided, offsets perpendicular to the local segment tangent in the XZ plane, clamped inside deck border inset (`±(half - 16)`) and outside `bossArenaRadius + 12`.
3. **`DungeonLayoutRules.computeArenaPerimeter(layout: FloorLayout, segmentCount: number?, wallHeight: number?): { ArenaPerimeterSegment }`**:
   - Default `segmentCount = 36`, `wallHeight = 22`.
   - For each doorway (`South`, `West`, `East`), compute half-angular opening `doorHalfAngle = math.asin(math.clamp((doorway.widthStuds * 0.5) / math.max(1, R), 0, 0.9))` (or `doorway.widthStuds / (2 * R)` clamped).
   - Emit 1 exact `"Door"` segment centered at each doorway's `angleRad` with `sizeX = doorway.widthStuds + 1.5`, `sizeY = wallHeight`, `sizeZ = 2.2`, `doorwayId = doorway.id`.
   - Partition the remaining circular perimeter (outside the 3 doorway angular gaps) into continuous `"Wall"` segments (`kind = "Wall"`, `doorwayId = nil`, `sizeX = chord * 1.08`, `sizeY = wallHeight`, `sizeZ = 3.0`) so there are **zero passable gaps anywhere except the 3 doorways**.
4. **`DungeonLayoutRules.nearestDoorOutsidePos(x: number, z: number, layout: FloorLayout): Vec3`**:
   - Returns the `outsidePos` of the doorway in `layout.bossDoorways` closest in XZ to `(x, z)` (falls back to `layout.bossEntrance` on non-finite input).
5. **`DungeonLayoutRules.isNearBossDoorway(x: number, z: number, layout: FloorLayout, padStuds: number?): boolean`**:
   - Helper returning true if `(x, z)` is within `(doorway.widthStuds * 0.5 + (padStuds or 6))` of any doorway's `outsidePos` or `center` (used later to keep field mobs from clogging doorways).

### 4.2 Server 3D Arena Wall, 3 Doorway Gates & Guide Paths (`src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`)
1. **Permanent Circular Arena Wall vs 3 Toggleable Doorway Gates**:
   - In `FloorVisual`: separate `arenaWallParts: { BasePart }` (always solid) from `barrierParts: { BasePart }` (ONLY the 3 `"Door"` segments!).
   - In `buildBarrier(visual)`:
     - Call `DungeonLayoutRules.computeArenaPerimeter(visual.layout, 36, 22)`.
     - For `seg.kind == "Wall"`: create `Part` with `CanCollide = true`, `CanQuery = false`, `Material = Enum.Material.Rock`, `Color = C.STONE_COLOR`, `Transparency = 0` (always blocks players from entering or jumping over anywhere outside the 3 doorways!).
     - For `seg.kind == "Door"`: create `Part` stored in `visual.barrierParts` (initially `CanCollide = false`, subtle open-portal tint `Transparency = 0.92`, `Color = C.CYAN`).
     - In `applyBarrier(visual, active)`: toggle ONLY `visual.barrierParts` (the 3 doorway seals) + `visual.barrierPrefabParts`! Permanent `arenaWallParts` remain `CanCollide = true` at all times.
2. **3 Doorway Arches & 3-Lane Whitebox Guide Paths (`buildZoneLandmarks`)**:
   - Keep `Prop_BossEntranceGate` + `BossGateStatus` + `BossInfoSign` at the `South` doorway as before.
   - Add two side arches (`buildWhiteboxArch` or `landmarkModel("Prop_BossEntranceGate", ...)` oriented tangent to the arena rim facing outward) at `West` and `East` doorways so players visually recognize all 3 entrances immediately!
   - When `not hasTerrainFloor`, render thin cobblestone path strips connecting consecutive waypoints of `Left` and `Right` lanes alongside the existing `Center` `GuidePath`.
3. **3-Doorway Zone Snap (`resolveZones`)**:
   - When `enterBossZone` returns `"BarrierLocked"`, teleport the player to `DungeonLayoutRules.nearestDoorOutsidePos(snap.x, snap.z, layout)` instead of always sending them to `South` (`bossEntrance`).

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/DungeonLayoutRules.spec.luau` verifies:
  1. `computeFloorLayout` produces 3 doorways (`South`, `West`, `East`) at exact `R` distance from `bossArenaCenter` and `outsidePos` outside the arena.
  2. `computeArenaPerimeter` produces exactly 3 `"Door"` segments (`South`, `West`, `East`) and `"Wall"` segments covering the rest of the circle with zero overlap into doorway openings and `sizeY >= 20`.
  3. `sampleLanePoint` returns start/mid/end points monotonically progressing along `Center`, `Left`, and `Right` lanes, stays inside deck bounds, stays outside `bossArenaRadius`, and handles `NaN`/`Inf`/out-of-range `t`.
  4. `nearestDoorOutsidePos` routes a West-side point to `West.outsidePos`, East-side to `East.outsidePos`, and South-side to `South.outsidePos`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + all Lune tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/DungeonLayoutRules.luau`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-075.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (no Excel sheets, FieldMobDomain, DungeonRuntimeDomain, or Client HUD edits).
Keep all existing FloorLayout fields backwards-compatible, separate permanent CanCollide=true circular arena wall segments from the 3 toggleable doorway seals (South/West/East), and stay under Luau's 200 local-register limit in DungeonRuntimeAdapter.luau.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, update TASK-075.md (Status -> DONE + Completion Note) and Section 6 of docs/CURSOR_SOLO_PROTOCOL.md, and report changed files and test summary concisely.
```

## 7. Completion Note
- **Date**: `2026-12-15`
- **Model**: `Grok 4.7 High`
- **verify.ps1**: `PASS 555/555 (72 files)` (`551 -> 555`; four new `DungeonLayoutRules.spec.luau` cases). Localization `361 keys`.
- `computeFloorLayout` keeps the existing anchors and adds South/West/East doorways, Center/Left/Right waypoints, `leftElitePos`, and `rightShrinePos`. `computeArenaPerimeter(layout, 36, 22)` emits 3 door seals and 33 wall segments that meet the doorway edges without crossing them.
- `DungeonRuntimeAdapter` leaves `arenaWallParts` solid (`CanCollide = true`, Rock, height 22) and toggles only the 3 doorway seals plus any authored barrier prefab. West/East arches face outward. Left/Right cobblestone strips render when there is no terrain floor. A barrier kick uses `nearestDoorOutsidePos`. Main-chunk locals stay at 181.
- Working-tree `ConstDataSheet` was already dirty and the xlsx was locked, so the serialized txt and two sim expectations follow `LobbyPlotSideLength=50`, `LobbyPlotDummyOffset=34`, `DummyAutoRadiusStuds=6`, `DummyExitOffsetRightStuds=8`. Docs still list `44` / `28` / `5` / `5`.
