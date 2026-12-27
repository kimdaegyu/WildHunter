# TASK-197: Collidable Dungeon Warp Portal Placed Behind Spawn Zone

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (verify.ps1 exit 0; PASS 1037/1037 tests, 110 files)
- **Pillar**: HackAndSlash

## 1. Goal (1-2 sentences)
Move the dungeon arrival warp portal (`Env_DungeonWarpGate` / `Prop_DungeonWarpGate`) slightly behind the player's warp spawn location so players never spawn inside the crystal, and register its solid collision profile in `EnvironmentProfiles` so `SceneryCollider` makes it physically collidable.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Config/EnvironmentProfiles.luau`
- `src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `docs/references/environment-baseline/README.md` *(update the excluded-model table note for `Env_DungeonWarpGate`)*
- `tests/unit/EnvironmentProfiles.spec.luau`
- `tests/unit/DungeonLayoutRules.spec.luau`

### Out of Scope (Do NOT touch)
- Do NOT change `layout.dungeonEntrance` spawn coordinates (`portalZ`) or `LegoTerrainRules.PLAZA_BACK` (`22`).
- Do NOT touch lobby portals (`Env_Lobby_BluePortalFountain`, `Env_PortalAltar`) or boss entrance gates.
- Do NOT touch client HUD, camera, combat, or cage carry modules.

## 3. Reference (Optional — KDS Reuse)
- Measured prefab bounds from `docs/references/environment-baseline/prefabs.json` (`Env_DungeonWarpGate`):
  - Overall bounds: `[-6.5, 0, -6.5]` to `[6.5, 7.5, 6.5]` (`13 × 7.5 × 13` studs).
  - Base plinth (`WarpGate_05_StoneDark`): `[-6.5, 0, -6.5]` to `[6.5, 0.85, 6.5]`.
  - Central crystal (`WarpGate_03_CrystalFacet` / `WarpGate_01_CrystalCoreGlow`): `[-2.15, 1.17, -2.15]` to `[2.15, 7.5, 2.15]` (outer glow `[-4.73, 0.72, -4.73]` to `[4.73, 7.5, 4.73]`).
- Start plaza geometry (`LegoTerrainRules.luau` line 1354): `StartPlaza` spans `X: [-32, 32]`, `Z: [portalZ - 30, portalZ + 22]`. Players spawn at `(0, deckY + 4, portalZ)` facing north (`-Z`).

## 4. Specification & Data Contracts
- **A. Pure Warp Portal Placement Helper (`src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules.luau`)**:
  ```luau
  -- Offset along +Z (behind the -Z-facing player spawn at dungeonEntrance).
  -- Env_DungeonWarpGate has half-depth 6.5 studs; +11 studs places its front edge at portalZ + 4.5
  -- (4.5 studs clear behind player spawn) and rear edge at portalZ + 17.5 (4.5 studs inside StartPlaza back edge portalZ + 22).
  DungeonLayoutRules.WARP_GATE_BACK_OFFSET_STUDS = 11

  -- Computes the world position for the visual/collidable warp portal prop slightly behind dungeonEntrance.
  function DungeonLayoutRules.computeWarpGatePos(layout: FloorLayout): Vec3
  ```
  - Returns `{ x = layout.dungeonEntrance.x, y = layout.originY, z = layout.dungeonEntrance.z + DungeonLayoutRules.WARP_GATE_BACK_OFFSET_STUDS }` (clamping/handling non-finite inputs safely).

- **B. Collidable Profile (`src/ReplicatedStorage/Shared/Config/EnvironmentProfiles.luau`)**:
  - Register `Env_DungeonWarpGate` with 2 solid collider boxes strictly within its measured `prefabs.json` bounds `[-6.5, 0, -6.5, 6.5, 7.5, 6.5]`:
    ```luau
    Env_DungeonWarpGate = {
        boxes = {
            box(0, 0.425, 0, 12.6, 0.85, 12.6),
            box(0, 4.1, 0, 4.6, 6.6, 4.6),
        },
    },
    ```
  - Verify every box stays strictly inside `[-6.5, 0, -6.5]` .. `[6.5, 7.5, 6.5]`:
    - Box 1: `X/Z = [-6.3, 6.3]`, `Y = [0.0, 0.85]` -> PASS.
    - Box 2: `X/Z = [-2.3, 2.3]`, `Y = [0.8, 7.4]` -> PASS.
  - Note: `SceneryCollider.attach` sets `CanCollide = true`, `CanQuery = true`, `Anchored = true` on `SceneryColliders/Box_1..2` automatically because `Present.placeGate` already calls `Present.recordScenery(gate, sourceName, 1)`.

- **C. Adapter Placement (`src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`)**:
  - In `buildZoneLandmarks` (around line 1875):
    - Replace `local warpPivot = CFrame.new(warp.x, deckY, warp.z)` with:
      ```luau
      local gatePos = DungeonLayoutRules.computeWarpGatePos(layout)
      local warpPivot = CFrame.new(gatePos.x, gatePos.y, gatePos.z)
      ```
    - Ensure `warpGate` gets `SceneryCollider` attached during scenery pass (verify `Present.placeGate` records `Env_DungeonWarpGate` in `Present.sceneryProfiles` and that `SceneryCollider.attach` runs for landmarks in `buildZoneLandmarks`! If `buildZoneLandmarks` runs *after* `applySceneryColliders`, call `SceneryCollider.attach` for `warpGate` explicitly or ensure the collider pass runs after `buildZoneLandmarks`!).
    - Also ensure the fallback whitebox `landmarkModel` (`buildWhiteboxArch`) if the 3D prefab is missing sets `CanCollide = true` on its pillars for `Prop_DungeonWarpGate` so even whitebox fallback is collidable.

- **D. Tests & Docs**:
  - Update `tests/unit/EnvironmentProfiles.spec.luau`: remove `or name == "Env_DungeonWarpGate"` from the nil-profile exclusion list so the automated bounds check validates `Env_DungeonWarpGate`'s boxes against `prefabs.json`, and assert `#profile("Env_DungeonWarpGate").boxes == 2`.
  - Update `tests/unit/DungeonLayoutRules.spec.luau`: add test verifying `computeWarpGatePos(layout)` is strictly behind `dungeonEntrance` (`gatePos.z > layout.dungeonEntrance.z + 6.5` so the 6.5-stud half-depth never overlaps spawn) and strictly inside `StartPlaza` back edge (`gatePos.z + 6.5 <= layout.dungeonEntrance.z + LegoTerrainRules.PLAZA_BACK`).
  - Update `docs/references/environment-baseline/README.md` to move `Env_DungeonWarpGate` from excluded models to the solid boxes table.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `EnvironmentProfiles.spec.luau` verifies `Env_DungeonWarpGate` has 2 valid finite collider boxes strictly inside `prefabs.json` bounds.
- [ ] `DungeonLayoutRules.spec.luau` verifies `computeWarpGatePos` clears the player spawn point (`frontEdge > dungeonEntrance.z`) and fits inside `StartPlaza` (`rearEdge <= portalZ + PLAZA_BACK`).
- [ ] `DungeonRuntimeAdapter.luau` places `Prop_DungeonWarpGate` at `computeWarpGatePos(layout)` with `SceneryCollider` active (`CanCollide = true`).
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-197.md and implement strictly within its Scope & Files and Data Contracts.
Verify whether SceneryCollider.attach runs before or after buildZoneLandmarks in DungeonRuntimeAdapter.luau so Env_DungeonWarpGate is guaranteed to receive its solid SceneryColliders folder in live runs.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter EnvironmentProfiles -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-197.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
