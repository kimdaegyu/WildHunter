# TASK-264: Keep Knocked-Out Players at Boss Arena Edge Instead of Center Teleport

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon` *(server-authoritative boss arena zone boundary, shape-aware containment geometry, and multiplayer physics safety)*
- **Fallback Escalation**: N/A (implemented directly by Antigravity)
- **Status**: DONE (1248/1248 tests)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
When a player in an active boss encounter is knocked or pushed outside the boss arena perimeter wall, clamp them right back to the nearest point inside the arena boundary edge (preserving their orientation and height) instead of teleporting them to the boss arena center (`layout.bossSpawn`).

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `tests/unit/DungeonLayoutRules.spec.luau`

### Out of Scope (Do NOT touch)
- Client knockback animation/VFX tuning (`CombatController.client.luau`)
- Boss combat FSM patterns or telegraph geometry (`BossCombatFSM.luau`)
- Gym Pen UI, offline gold flights, or capture cage cutscenes (covered by `TASK-265` and `TASK-266`)

## 3. Reference (Optional — KDS Reuse)
- N/A

## 4. Specification & Data Contracts
- **Inputs / Types**:
  ```luau
  -- In DungeonLayoutRules.luau
  DungeonLayoutRules.ARENA_EDGE_CLAMP_INSET = 2.5 -- Wall half-thickness (1.5) + player clearance (1.0)

  function DungeonLayoutRules.clampInsideBossArena(
      x: number,
      z: number,
      layout: FloorLayout,
      inset: number?
  ): Vec3
  ```
- **Rules & Edge Cases**:
  1. `clampInsideBossArena(x, z, layout, inset?)`:
     - Uses `safeInset = math.clamp(finiteOr(inset, ARENA_EDGE_CLAMP_INSET), 0, math.max(0, layout.bossArenaRadius - 1))`, `safeR = math.max(0, layout.bossArenaRadius - safeInset)`.
     - Non-finite `x` or `z`, or non-finite `layout.bossArenaCenter` / `layout.bossArenaRadius <= 0`: returns `{ x = center.x, y = layout.originY, z = center.z }` safely.
     - If `(dx, dz)` is already inside `containsArenaOffset(layout.bossArenaShape, dx, dz, safeR)`, returns `{ x = x, y = layout.originY, z = z }` unchanged.
     - **`"Circle"`** (default): radially projects `(dx, dz)` onto radius `safeR` (`center + unit(dx, dz) * safeR`).
     - **`"SquareCourt"`**: clamps `dx` and `dz` independently to `[-safeR, safeR]`.
     - **`"Octagon"`**: clamps to the closest point inside the regular octagon `|dx| <= safeR`, `|dz| <= safeR`, `(|dx| + |dz|) * INV_SQRT2 <= safeR` (exact orthogonal projection onto the clipped diagonal face when `|dx| + |dz| > safeR * sqrt(2)` after box clamp).
  2. `DungeonRuntimeAdapter.luau` (`resolveZones`):
     - Shape-aware perimeter check: `outsideWall = not DungeonLayoutRules.containsArenaOffset(layout.bossArenaShape, dx, dz, layout.bossArenaRadius)`.
     - When `inZone and outsideWall` and `runtime.session.barrierActive`:
       - Compute `edge = DungeonLayoutRules.clampInsideBossArena(snap.x, snap.z, layout)`.
       - Preserve the character's current facing rotation (`root.CFrame.Rotation`) and keep current `Y` if above `layout.originY - 4` (otherwise fallback to `layout.bossSpawn.y`), pivoting to `CFrame.new(edge.x, keepY, edge.z) * root.CFrame.Rotation` and zeroing horizontal linear velocity & angular velocity.
       - Never teleport the player to `layout.bossSpawn` center!

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] Unit tests cover `clampInsideBossArena` for `Circle`, `SquareCourt`, `Octagon`, already-inside points, exact-boundary points, custom `inset`, and `NaN`/`Inf` inputs.
- [ ] Clamped output is always guaranteed to satisfy `DungeonLayoutRules.isInsideBossArena(out.x, out.z, layout)` when `layout.bossArenaRadius > ARENA_EDGE_CLAMP_INSET`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`).
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Handoff Prompt (Copy & Paste)
> Executed directly by **Antigravity (`Gemini Neon`)**.
