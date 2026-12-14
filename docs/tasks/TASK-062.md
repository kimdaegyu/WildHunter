# TASK-062: Hack-and-Slash Field Mob Pack Spawning, Pack Aggro Chaining & Death Knockback Feel

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: HackAndSlash

## 1. Goal (1-2 sentences)
Cluster field dungeon mobs into cohesive 5–7 mob packs with pack-aggro chaining when any pack member is struck, and add crisp client-side death knockback tumble on kill so sweeping through mob packs with `E -> R -> Q` delivers authentic Diablo-style Hack-and-Slash momentum.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Domain/FieldMobDomain.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau`
- `tests/sim/FieldFarming.spec.luau`

### Out of Scope (Do NOT touch)
- `CombatActionFSM.luau`, `CombatSessionDomain.luau`, `CombatRuntimeAdapter.luau`, `CombatController.client.luau` (`TASK-059..061`).
- `DungeonLayoutRules.luau`, `DungeonRuntimeAdapter.luau` (boss arena & mob replication protocol remain unchanged).
- Any `.xlsx` / `.txt` / `.csv` files.

## 3. Reference (Optional — KDS Reuse)
- Pure domain logic stays inside `FieldMobDomain.luau` with zero Roblox globals and zero wire-format changes to `MobMotionCodec`.

## 4. Specification & Data Contracts

### 4.1 Pack Spawning (`FieldMobDomain.luau`)
1. Export constants for testability:
   ```luau
   FieldMobDomain.PACK_TARGET_SIZE = 6       -- target 5..7 mobs per pack
   FieldMobDomain.PACK_RADIUS_STUDS = 12     -- tight cluster radius around each pack anchor
   FieldMobDomain.PACK_AGGRO_RADIUS_STUDS = 24
   ```
2. Update initial mob home-point generation in `FieldMobDomain.createSwarm` (while preserving deterministic layout, `fieldHuntZone` clamping, and `isSafeFromFieldMobs` safety):
   - Group total spawned mobs (`N`) into `packCount = math.max(1, math.floor((N + 5) / 6))` packs (e.g., 16 mobs -> 3 packs of 6/5/5 mobs; 24 mobs -> 4 packs of 6 mobs; `TempSwarmTestCount = 100` -> ~17 packs across the field).
   - Distribute pack anchor centers evenly inside `fieldHuntZone` (inset by `PACK_RADIUS_STUDS` from zone borders and strictly outside `isSafeFromFieldMobs`).
   - Place each mob in a pack in a deterministic ring/spiral offset around its pack anchor within `[3, PACK_RADIUS_STUDS]` studs (never overlapping at `(0, 0)`), clamped inside `fieldHuntZone` and verified `not isSafeFromFieldMobs`.
   - On respawn, mobs respawn at their pack's home position (`homeX`, `homeZ`) as before so pack structure persists throughout farming sessions.

### 4.2 Pack Aggro Chaining (`FieldMobDomain.luau`)
- Inside `FieldMobDomain.applyPlayerCleave`:
  - Whenever at least one mob is hit (`#hits > 0`), for every hit mob `(hx, hz)`, scan all other **alive** mobs in `nextSwarm.mobs` whose XZ distance to `(hx, hz)` is `<= PACK_AGGRO_RADIUS_STUDS` (and whose current `targetUserId == nil` or different only when idle — specifically, if `mob.targetUserId == nil`, immediately assign `mob.targetUserId = cmd.userId` and transition `mob.state = "Chase"` if it was `"Idle"`).
  - Never pull mobs inside safe zones (`isSafeFromFieldMobs` check remains respected during `stepSwarm` leash logic).

### 4.3 Client Death Knockback Tumble (`FieldMobController.client.luau`)
- Purely cosmetic client-side knockback animation on `MobVisual` when a mob transitions from alive (`hp > 0`) to dead (`hp <= 0` or `state == "Dead"`):
  - Record `deathKnockAt = now`, `deathDirX / deathDirZ` (normalized horizontal vector away from `LocalPlayer`'s `HumanoidRootPart` position, falling back to `-root.CFrame.LookVector`), and `deathOrigin = Vector3`.
  - Over `DEATH_KNOCK_DURATION = 0.35s` (within existing `DEAD_GRACE_SEC = 0.6s`):
    - Apply an ease-out horizontal slide (`DEATH_KNOCK_DIST = 6.5` studs, `t = 1 - (1 - u)^2`), a small vertical hop (`math.sin(u * math.pi) * 1.6` studs), and a quick tilt (`CFrame.Angles(u * math.rad(75), 0, 0)`) inside the existing batched `Workspace:BulkMoveTo` frame pass (zero physics parts, zero per-mob `Humanoid` creation, zero extra RemoteEvents).
    - When `ReducedVfx` is enabled (`ClientSettingsStore.get().reducedVfx`), reduce knockback distance to `3.5` studs and skip vertical hop to keep mobile visuals clean.
    - Reset death-knock state cleanly when the mob respawns (`alive == true`).

### 4.4 Edge Cases
- `N = 1` or `N = 3` mobs still form 1 valid pack cleanly inside `fieldHuntZone`.
- `TempSwarmTestCount = 100..150` forms packs evenly without placing any mob inside `WarpArrival`, `BossEntrance`, or `BossArena` safe zones.
- Pack aggro chaining MUST NOT retarget dead mobs, MUST NOT assign aggro to invalid/0 `userId`, and MUST NOT mutate the input `swarm` table.
- Respawning a previously knocked-back mob in `FieldMobController` MUST restore upright orientation (`pitch = 0`) and normal transparency immediately.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/sim/FieldFarming.spec.luau` verifies:
  1. B1F swarm (16 mobs) spawns in cohesive packs (each mob has multiple neighbors within `2 * PACK_RADIUS_STUDS`) and every mob lies inside `fieldHuntZone` and outside all safe zones.
  2. Wide cleave (`maxTargets = 16`) on a pack hits multiple clumped mobs simultaneously and chains aggro (`targetUserId = cmd.userId`) to nearby un-hit pack members within `PACK_AGGRO_RADIUS_STUDS` while leaving distant packs unaffected.
  3. Existing `FieldSwarmScale.spec.luau` (100+ mob stress test) still passes with zero safe-zone violations.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content check + all Lune tests).
- [x] Zero Roblox engine globals inside `FieldMobDomain.luau`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-062.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 7. Result
- `verify.ps1` PASS `487/487` (67 files).
- Field swarms spawn in 5–7 mob packs inside the hunt zone; hitting a pack chains Chase aggro to nearby idle members within 24 studs.
- Client death presentation keeps the corpse for the existing 0.6s grace and plays a 0.35s knockback tumble, shortened under Reduced VFX.
- Changed files: `FieldMobDomain.luau`, `FieldMobController.client.luau`, `FieldFarming.spec.luau`.
