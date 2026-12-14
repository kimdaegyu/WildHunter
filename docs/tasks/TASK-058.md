# TASK-058: Flat Lobby and Stage Terrain on the Current Layout

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE
- **Pillar**: HackAndSlash

## 1. Goal (1-2 sentences)
Repaint Lobby and Stage 1 terrain so the dirt path, entrance pads, and boss disc sit on the current stage anchors, and every terrain column uses one occupancy profile so the walk surface stays a single plane. The 30-stud border parts stay outside that plane.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/EnvironmentRules.luau`
- `tests/unit/EnvironmentRules.spec.luau`
- `scripts/studio/generate_flat_terrain.luau`

### Out of Scope (Do NOT touch)
- `DungeonDataSheet` columns, dungeon instance create/join, and border part geometry (`TASK-056`, `TASK-057`).
- `docs/GDD.md`, `docs/DATA_SCHEMA.md`, `docs/ARCHITECTURE.md`.

## 3. Specification & Data Contracts
`EnvironmentRules.flatFillLayers(surfaceY)` returns the three FillBlock layers that already sit under the grass:

- `surfaceY - 12` occupancy `0.5`
- `surfaceY - 8` occupancy `1`
- `surfaceY - 4` occupancy `0.5`

A top voxel at occupancy `1` lifts the walk surface by about 2 studs. Lobby plaza and the boss disc must not use that pattern.

`EnvironmentRules.dungeonTerrainKind(x, z, layout, pathHalfWidth?)` returns `"arena"`, `"path"`, or `"field"` from the current layout. Arena wins over the path. The path is the guide segment plus the entrance disc and the boss-entrance disc. On a 500-stud deck that is portal `z = 210`, boss entrance `z = 30`, arena center `z = -84`, radius `100`.

The studio painter writes those layers across the whole 500-stud lobby (`Y = 0`) and stage slot 1 (`Y = -500`). Materials change. Occupancy does not. Borders are not terrain.

## 4. Acceptance Criteria (Automated Tests Only)
- [x] Flat-fill layers for `Y = 0` and `Y = -500` match the grass column.
- [x] Terrain kind hits the new portal, path, boss entrance, and the sheet arena.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.

## 5. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-058.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 6. Result
- `verify.ps1` PASS `478/478` (67 files).
- Lobby and Stage 1 walk surfaces are one plane: lobby `Y = 0`, stage slot 1 `Y = -500`. Occupancy is `0.5 / 1 / 0.5` on every column. A full top voxel lifts the surface about 2 studs, so the painter does not use `flatTerrainCap`.
- Stage 1 follows the current sheet (`BossArenaDiameter = 150`, `PortalToBossDist = 180`): portal `z = 210`, boss entrance `z = 30`, arena center `z = -59`, radius `75`. Materials are Grass, Ground, and Limestone.
- Lobby stone is `Pavement` tinted `(164, 158, 146)`. `Slate` kept the same voxels but its collision surface waved by about 0.7 studs. The open Studio place was repainted in Edit mode.
