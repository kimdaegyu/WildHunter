# TASK-055: Use a Flat Boss Arena Material

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Replace the Stage 1 boss-arena terrain material so the floor is one flat plane. Rock keeps a wavy collision mesh even when every voxel is full.

## 2. Scope & Files
### Modify
- `src/ReplicatedStorage/Shared/Rules/EnvironmentRules.luau`
- `tests/unit/EnvironmentRules.spec.luau`
- `scripts/studio/generate_flat_terrain.luau`

### Out of Scope (Do NOT touch)
- Lobby paint, telegraph sizes, boss FSM, other biome arena materials.
- Excel, localization, `default.project.json`.

## 3. Specification & Data Contracts
`ForestCavern` (B1F–B3F) `terrainMaterials.arena` changes from `Rock` to `Limestone`.

A full limestone cap stays on one height. The same occupancy filled with Rock varies by about a stud, which hides skill telegraphs. The generator fallback for `ForestCavern` uses the same arena name.

## 4. Acceptance Criteria (Automated Tests Only)
- [x] `getAtmospherePreset` for a Forest Cavern floor reports arena `Limestone`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.
- [x] Zero Roblox engine globals inside `Shared/Rules/`.

## 5. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-055.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 6. Result
- B1F–B3F boss arenas now use `Limestone`. Rock was wavy even with a full voxel cap.
- The open Stage 1 arena was repainted in Studio. Interior samples sit on one height, span `0`.
- `verify.ps1`: `PASS 477/477 (67 files)`.
