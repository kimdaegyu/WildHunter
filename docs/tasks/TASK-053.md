# TASK-053: Lift Boss Telegraphs Above the Terrain Walk Surface

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Show boss skill damage areas as neon floor markers that sit on top of Smooth Terrain instead of inside it.

## 2. Scope & Files
### Modify
- `src/ReplicatedStorage/Shared/Rules/EnvironmentRules.luau`
- `tests/unit/EnvironmentRules.spec.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`

### Out of Scope (Do NOT touch)
- Hit detection (`isPointInTelegraph`), boss FSM timing, mob attacks, VFX particle counts, terrain generation.
- Excel, localization, `default.project.json`.

## 3. Specification & Data Contracts
The markers are 0.06 studs thick with tops at `originY + 0.18` and `+ 0.24`. The terrain walk surface is about 2 studs above that fill, so the neon is inside the terrain mesh.

Update `DUNGEON_FLOOR_LAYERS` only for the two telegraph rows. Other floor offsets stay put. Tops stay strictly above `safePadTopOffset`:
- `telegraphBaseTopOffset = 0.65`, `telegraphBaseThickness = 0.18`
- `telegraphFillTopOffset = 0.95`, `telegraphFillThickness = 0.18`

Those offsets are measured from the **walk surface**, not from a buried `originY`.

```luau
function EnvironmentRules.resolveTelegraphSurfaceY(floorY: number, raycastHitY: number?): number
```

- Non-finite `floorY` becomes `0`.
- Missing or non-finite `raycastHitY` returns `floorY`.
- A hit is used only when `floorY - 2 <= hit <= floorY + 6` (covers the current +2 stud terrain shell and the sunk floor). Otherwise return `floorY`.

In `DungeonRuntimeAdapter` when a telegraph is spawned, raycast `Workspace.Terrain` only from `(originX, floorY + 8, originZ)` downward 16 studs. Store the resolved surface on the telegraph and pass it to `computeSlabCenterY` instead of raw `floorY`. Base transparency becomes `0.4` so the amber shape reads on grass. Fill transparency is unchanged.

## 4. Acceptance Criteria (Automated Tests Only)
- [x] Layer tops stay strictly ascending, with the new telegraph offsets and thicknesses.
- [x] `resolveTelegraphSurfaceY` covers nil, NaN, in-band hits (`-498` on floor `-500`), and out-of-band hits.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.
- [x] Zero Roblox engine globals inside `Shared/Rules/`.

## 5. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-053.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 6. Result
- Telegraph tops sit 0.65 and 0.95 studs above the raycast walk surface, thickness 0.18.
- Base transparency is 0.4 so the amber shape reads on grass.
- `verify.ps1`: `PASS 476/476 (67 files)`.
- Studio confirmed by the user on 2026-12-14: boss skill floor markers are visible.
