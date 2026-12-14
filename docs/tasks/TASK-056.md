# TASK-056: Dungeon Sheet Layout Metrics and Low-Poly Border

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE
- **Pillar**: HackAndSlash

## 1. Goal (1-2 sentences)
Drive each dungeon's boss-arena diameter and portal-to-boss distance from `DungeonDataSheet`, move the entrance portal toward the deck edge, and describe a 30-stud perimeter as four boxes so the runtime can build it with very few vertices.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Table/DungeonDataSheet.xlsx`
- `src/ReplicatedStorage/Shared/Table/DungeonDataSheet.txt` (via `sync-content.ps1`)
- `src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules.luau`
- `src/ReplicatedStorage/Shared/Rules/EnvironmentRules.luau`
- `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau`
- `src/ServerScriptService/Server/Domain/FieldMobDomain.luau`
- `scripts/studio/generate_flat_terrain.luau`
- `tests/unit/DungeonLayoutRules.spec.luau`
- `tests/unit/DungeonTableLoader.spec.luau`
- `tests/unit/EnvironmentRules.spec.luau`
- `tests/unit/Zone1LayoutAndPreview.spec.luau`
- `tests/sim/BossTimelines.spec.luau`

### Out of Scope (Do NOT touch)
- Create/Join session flow and the dungeon selector buttons (`TASK-057`).
- `docs/GDD.md`, `docs/DATA_SCHEMA.md`, `docs/ARCHITECTURE.md`.

## 3. Specification & Data Contracts
Remove `OriginY` from `DungeonDataSheet`. Loaded floors keep `originY = 0` until an instance assigns a slot height.

Add columns (all 15 floors):
- `EntryMode`: `Party` (aliases accepted by the loader: `Solo` / `개인용`, `Party` / `파티용`)
- `BossArenaDiameter`: `200` (studs, the diameter)
- `PortalToBossDist`: `180` (studs from the entrance portal to the boss-area entrance)

`DungeonLayoutRules.computeFloorLayout(floor, originY, sizeStuds, options?)`:
- Default diameter `200` (radius `100`), default portal distance `180`.
- Portal sits on `x = 0` and `z = size/2 - 40` (closer to the +Z edge than the old `z = 140`).
- Boss entrance is that distance toward `-Z`. Arena center sits one gap plus the radius further toward `-Z`.
- On a 500-stud deck the unclamped result is portal `z = 210`, boss entrance `z = 30`, arena center `z = -84`, radius `100`.
- Hunt zone lies between the boss-entrance safe circle and the warp safe circle.
- `originYForSlot(slotIndex) = -500 * slotIndex` for positive integers (`1 → -500`, `3 → -1500`). Invalid slots return nil.
- `computeBorderWalls(layout)` returns exactly 4 boxes, each `sizeY = 30`, thickness `10`, outside the deck.

`EnvironmentRules.borderMaterial(floor)`: `Grass` for Forest Cavern and Mossy Mire, `Rock` otherwise.

Field mobs pass the floor's diameter and portal distance into the layout. The studio terrain script paints a slot band at `-500 * slot` using the same layout defaults.

## 4. Acceptance Criteria (Automated Tests Only)
- [x] Layout test locks the 500-stud anchors, the 200-stud arena, the edge portal, and 4 border boxes of height 30.
- [x] Loader test reads the new columns and ignores `OriginY`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.

## 5. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-056.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 6. Result
- `verify.ps1` PASS 478/478 (67 files). All 15 floors default to `EntryMode=Party`, `BossArenaDiameter=200`, `PortalToBossDist=180`. A 500-stud deck places the portal at `z=210`, the boss entrance at `z=30`, and the arena center at `z=-84` with radius `100`. Borders are four 30-stud boxes. `OriginY` is no longer a sheet column; loaded floors stay at `originY=0` until a slot places them.
