# TASK-134 - Biome arena runes and Gymnimals motif atlas

- **Owner** Codex
- **Recommended Cursor Model** `Grok 4.7 High`
- **Status** REVIEW
- **Pillar** BossAction

## 1. Goal
Decorate dungeon arenas while keeping damage indicators legible. Register CMN_07 through CMN_10 without adding gameplay items.

## 2. Scope & Files
- LegoTerrainRules, DungeonRuntimeAdapter and tests/unit/LegoTerrainRules.spec.luau
- assets/textures/runes, assets/atlases/GymMotifs, atlas-config.json, scripts/build_atlases.py, Core/GymMotifUtil and atlas manifests
- Art master and scripts/build_dungeon_art_master.py

### Out of Scope
Tutorial, combat timing, inventory rows, existing HUD IDs, gameplay balance and git push.

## 3. Reference
Art master sheets 04 and 05. The atlas uses the numeric suffix of each CMN ID.

## 4. Specification & Data Contracts
`arenaRune(biome: string, originY: number, radius: number)` returns nil for unknown biomes, non-finite coordinates or nonpositive radii. Otherwise return texture, size = 1.84 * radius, topY = originY + 0.01, transparency = 0.65 (canyon 0.76, volcanic 0.48, frost 0.45). Use one noninteractive top decal per scenery model facing the entrance. Pack static IDs 7-10 in 128px cells. Preserve the 512px banner source.

## 5. Acceptance Criteria
- Five distinct assets and valid dimensions. Test invalid inputs and lowering floors.
- Full verification exits 0. Atlas rebuild retains numeric slots.

## 6. Handoff Prompt (Copy & Paste)
```text
Use Grok 4.7 High. Read docs/tasks/TASK-134.md. Stay within scope and preserve Out of Scope systems.
Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 and report the result.
```
