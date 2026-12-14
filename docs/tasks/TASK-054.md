# TASK-054: Flatten Boss Arena Terrain

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Make each dungeon's boss arena a single flat terrain plane so skill telegraphs are not swallowed by a lumpy floor.

## 2. Scope & Files
### Modify
- `src/ReplicatedStorage/Shared/Rules/EnvironmentRules.luau`
- `tests/unit/EnvironmentRules.spec.luau`
- `scripts/studio/generate_flat_terrain.luau`

### Out of Scope (Do NOT touch)
- Lobby paint, telegraph hit tests, boss FSM, dungeon biome material names.
- Excel, localization, `default.project.json`.

## 3. Specification & Data Contracts
The 2-stud fill sink leaves the top voxel about half full. Marching cubes then ripples the boss arena, and a flat neon marker clips through the highs.

```luau
export type FlatTerrainCap = {
	surfaceY: number,
	solidMinY: number,
	airMaxY: number,
}

function EnvironmentRules.flatTerrainCap(surfaceY: number): FlatTerrainCap
function EnvironmentRules.voxelOverlapsDisc(
	minX: number,
	minZ: number,
	centerX: number,
	centerZ: number,
	radius: number
): boolean
```

- `flatTerrainCap` snaps `surfaceY` to the 4-stud grid (`-500` stays `-500`, `-501` becomes `-500`). `solidMinY = surfaceY - 4`, `airMaxY = surfaceY + 4`. Non-finite input uses `0`.
- `voxelOverlapsDisc` treats `(minX, minZ)` as the voxel's minimum corner. The voxel overlaps the disc when its center is within `radius + 2` of the disc center. Non-finite or non-positive radius returns `false`.

The Studio generator, after painting a dungeon floor, rewrites that cap inside the boss arena disc: the lower voxel is occupancy `1` with the floor's arena material, and the upper voxel is air occupancy `0`. Columns outside the disc are left as read.

## 4. Acceptance Criteria (Automated Tests Only)
- [x] Cap snapping and disc overlap match the cases above, including a voxel just inside and just outside radius `64` at center `(0, -110)`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.
- [x] Zero Roblox engine globals inside `Shared/Rules/`.

## 5. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-054.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 6. Result
- Boss arena columns end in one full voxel and empty air above it, so the walk plane is flat.
- `verify.ps1`: `PASS 477/477 (67 files)`.
- The open Studio place was not connected, so the live B1 arena updates when `generate_flat_terrain.luau` is run again.
