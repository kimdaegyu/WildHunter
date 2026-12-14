# TASK-052: Sink Terrain Walk Surface and Widen Lobby Flagstone Plaza

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE
- **Pillar**: Infra / Idle / HackAndSlash

## 1. Goal (1-2 sentences)
Drop the generated Smooth Terrain walk surface onto the authored floor (`Y = 0` in the lobby, `OriginY` on each dungeon floor), and repaint the lobby hub as a wider flat flagstone disc in the reference stone color.

## 2. Scope & Files
### Modify
- `src/ReplicatedStorage/Shared/Rules/EnvironmentRules.luau`
- `tests/unit/EnvironmentRules.spec.luau`
- `scripts/studio/generate_flat_terrain.luau`

### Out of Scope (Do NOT touch)
- Dungeon biome material names, mob/player spawn Y, `TerrainFloorProbe.luau`, whitebox adapters.
- Excel, localization, `default.project.json`, GDD / ARCHITECTURE.
- Props, waterfalls, and a custom stone texture. The disc stays a terrain material.

## 3. Specification & Data Contracts
`FillBlock` / `FillCylinder` leave the walk surface about 2 studs above the filled top. Live rays: lobby `1.80` vs floor `0`, B1 `-498` vs floor `-500`.

```luau
EnvironmentRules.TERRAIN_FILL_SINK = 2

function EnvironmentRules.computeTerrainFillBox(
	originY: number,
	sizeStuds: number?,
	thicknessStuds: number?
): TerrainSlabBox
```

- `topY` and sizes match `computeTerrainSlabBox` (the walk surface the probe still samples).
- `centerY = computeTerrainSlabBox(...).centerY - TERRAIN_FILL_SINK`.
- `0` → `topY = 0`, `centerY = -6`. `-500` → `topY = -500`, `centerY = -506`.

Lobby paint changes inside `LOBBY_FLOOR_PAINT` (defensive copy unchanged):
- `plazaRadius = 75` (red ring on the lobby screenshot is ~58% of the way to the pen centers at 130).
- `stoneMaterial = "Slate"` (flat plates; replaces bumpy `Cobblestone`).
- `stoneColor = {164, 158, 146}` from the lit flagstone faces in the reference crop.
- Lawn, dirt, decoration off, path width, and dummy pad stay as in TASK-051.

Lobby atmosphere `terrainMaterials.path` becomes `"Slate"`. `primary` stays `LeafyGrass`, `arena` stays `Ground`.

The Studio generator paints with `computeTerrainFillBox` (fallback subtracts the same 2 studs) and writes the stone tint onto `Slate`.

## 4. Acceptance Criteria (Automated Tests Only)
- [x] Fill box sink and the updated lobby stone contract are locked, including a defensive paint copy.
- [x] `computeTerrainSlabBox` voxel snapping is unchanged.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.
- [x] Zero Roblox engine globals inside `Shared/Rules/`.

## 5. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-052.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 6. Result
- Fill center drops 2 studs (`0 → centerY -6`, `-500 → centerY -506`) so the walk surface meets the authored floor.
- Lobby stone disc radius is 75, material `Slate`, tint `(164, 158, 146)`.
- `verify.ps1`: `PASS 475/475 (67 files)`.
