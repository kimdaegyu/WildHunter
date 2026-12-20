# TASK-133 — Place biome clusters and lobby and B15F landmarks

- **Owner** Codex
- **Recommended Cursor Model** `Grok 4.7 High`
- **Status** DONE. Cloud v96, 760/760. All 51 meshes reviewed in Studio.
- **Pillar** HackAndSlash

## 1. Goal
Give the outer lanes biome-specific silhouettes and mark the lobby portal, guild and final arena.

## 2. Scope & Files
- `scripts/blender/{build_landmarks,generate_env_pack}.py`, seven GLBs in `assets/meshes/env/`, `scripts/build_dungeon_art_master.py` and its generated workbook.
- `scripts/studio/{normalize_env_prefabs,build_lego_lobby}.luau`
- `src/ReplicatedStorage/Shared/Rules/LegoTerrainRules.luau`, `tests/unit/LegoTerrainRules.spec.luau`
- `src/ServerScriptService/Server/Adapters/{DungeonRuntimeAdapter,LobbyWhiteboxAdapter}.luau`

### Out of Scope
Walkability, combat, saves, rune decals, characters, changes to existing portal triggers and git push.

## 3. Reference
See the dedicated environment sheet, rows 3, 4, 15, 21, 27, 33 and 35. Blender render in `docs/references/track1_landmarks.png`.

## 4. Specification & Data Contracts
- Extend `computeDungeonPropPlacements(layout: DungeonLayoutRules.FloorLayout, map: DungeonWalkableMap, biomeId: string?): { PropPlacement }` with optional `prefab: string?`. Keep existing kinds and positions. For pine slots in MossyMire, SunlitCanyon, VolcanicDepths and FrostAbyss use the matching cluster, facing inward with yaw offset ±0.22 rad. Cap scale at (222 − |x|) / 10. Keep the original model when unavailable.
- `crownPosition(floor: number, map: DungeonWalkableMap): { x: number, y: number, z: number }?` returns nil except on floor 15. Use arena center X, water level − 0.25 and center Z − radius − 16.
- Use the fountain at the lobby origin in Edit and at runtime, with altar fallback. Keep PortalPit. Place the optional pavilion at X 0, grass height, Z −236.
- Import with Upload ON and Single Mesh OFF. Preserve WHnn swatches, validate mesh IDs and counts, scale by authored height and set bottom-center pivots. Anchor and disable collision, touch and queries.

## 5. Acceptance Criteria
- [x] Tests check fallback, cluster selection, bounds, orientation and B15-only placement.
- [x] Full verification passes with pure terrain rules.

## 6. Handoff Prompt (Copy & Paste)
```text
Read docs/tasks/TASK-133.md and use Grok 4.7 High for remaining implementation work.
Respect Out of Scope. Preserve existing verified changes. Do not mark Studio assets DONE before visual review.
Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 and report the exit code.
```
