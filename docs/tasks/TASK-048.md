# TASK-048: Silence HRD Joint Warnings, Fix Skinned Boss Grounding, and Shared 100+ Field Mob Collision System

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(all three changes are tightly scoped with exact pure-Luau collision/grounding contracts, zero-GC client solver hooks, and deterministic Lune tests below)*
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: TODO
- **Pillar**: BossAction / HackAndSlash / Infra (Phase 4.8 — Combat Polish & 100+ Swarm Collision)

## 1. Goal (1-2 sentences)
Eliminate the two Studio `HumanoidRigDescription:GetJointFromName` warnings (`HumanoidRootPart`, `boss1_tail`), keep `Stage1/Boss` permanently grounded on the arena floor across `Idle` and `Attack` clips (never sinking underground), and ship a shared, zero-physics, $O(N)$ 2D circular collision system (`MobCollisionRules`) for **100+ field mobs** across **1–4 players per floor** with dodge-through escape from surrounds.

## 2. Root-Cause Diagnosis & Architecture Design
1. **HRD Warning Noise (`AnimationDriver.luau:225-238`)**:
   - `boneFromJoint()` called `rigDesc:GetJointFromName(poseName)` *before* checking `RigRetargetRules.resolveHrdJointCandidates(poseName)`. Roblox's C++ implementation prints `The provided name is not a valid joint or part name: HumanoidRootPart` / `boss1_tail` to Output even inside `pcall`.
   - **Fix**: Check `#RigRetargetRules.resolveHrdJointCandidates(poseName) > 0` first; return `nil` immediately for non-R15 pose names without ever calling `GetJointFromName`.
2. **Boss Sinking Underground in Idle & Rising During Attack (`AnimationDriver.luau:330-335`)**:
   - `buildRetargetedKfs()` passed `applyTranslation = RigRetargetRules.isRootPoseName(poseName)` (`true` for `LowerTorso`), injecting raw R15 `LowerTorso.CFrame.Position` into `mixamorig:Hips.Transform.Position`.
   - On a scaled skinned `MeshPart` (`Stage1/Boss` `Size.Y = 11.994`), Roblox scales `Bone.Transform.Position` by the mesh's import scale factor, turning a small R15 `Idle` hip offset into a ~7–8 stud plunge straight into the arena floor; when an attack clip plays with `Position.Y ≈ 0`, the boss pops back up above ground, then drops underground again on return to `Idle`.
   - **Fix**:
     - Pass `applyTranslation = false` in `AnimationDriver.buildRetargetedKfs` (rotation-only bone retargeting; boss horizontal lunge is already driven by server `MoveDist` and CC ground drop is driven by `BossPoseRules.resolveAnimatedGroundOffsetY`).
     - Add a pure safety floor clamp `BossPoseRules.resolveStandingGroundCorrectionY(...)` so even if any future skinned-boss clip pushes a live foot/core bone below the floor plane, the root lifts smoothly and never sinks below ground.
3. **100+ Field Mob Shared Collision System (1–4 Players, Zero Roblox Physics Overhead)**:
   - **Why NOT `CanCollide = true`**: 100+ `Anchored` R15 mobs (`1,500+` parts) teleported via `BulkMoveTo` thrash Roblox's broadphase and fling `Humanoid` players.
   - **Shared Pure 2D Circle Solver (`MobCollisionRules.luau`)**:
     - **Layer 1 (Server, 10Hz, $O(N)$)**: Existing spatial-hash mob-vs-mob separation in `FieldMobDomain`.
     - **Layer 2 (Server, 10Hz, $O(N \times P),\ P \le 4$)**: `MobCollisionRules.resolveMobAgainstPlayers` keeps every alive mob strictly outside `mobRadius + playerRadius` (`2.8` studs) for all 1–4 alive players on the floor, forming a clean surrounding ring instead of mobs clipping inside players.
     - **Layer 3 (Client, 60Hz, Zero-GC $O(K),\ K \le 8$)**: Inside `FieldMobController.client.luau`'s existing `renderMobs` loop, collect up to `8` nearest visible alive mobs within an 8-stud XZ / 6.5-stud Y box into a pre-allocated reusable buffer (zero per-frame table allocation), then run `MobCollisionRules.resolvePlayerMobPushout` + `stripInwardVelocity` so the player slides smoothly around mobs without clipping through them.
     - **Layer 4 (Dodge Escape)**: While the player is dodge-rolling (`player:GetAttribute("CombatDodging") == true`, synced by `CombatController.client.luau`), `allowPassThrough = true` lets the player roll out of a 100-mob body-block surround (boss hard barrier remains non-passable).
     - **Extra Network Traffic**: **0 bytes** (reuses existing 24-byte `UnreliableRemoteEvent` mob motion packets).

## 3. Scope & Files
### Create — Pure Rules & Tests (`--!strict`, ZERO Roblox globals)
- `src/ReplicatedStorage/Shared/Rules/MobCollisionRules.luau`
- `tests/unit/MobCollisionRules.spec.luau`

### Modify
- `src/ReplicatedStorage/Core/AnimationDriver.luau`
- `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `src/ServerScriptService/Server/Domain/FieldMobDomain.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
- `tests/unit/BossPoseAndFeel.spec.luau`
- `tests/sim/FieldSwarmScale.spec.luau`

### Out of Scope (Do NOT touch)
- Excel data sheets (`src/ReplicatedStorage/Shared/Table/*.xlsx` / `.txt`) and `src/localization/WildHunter.csv`.
- `PrefabRegistry.luau`, `PrefabContractRules.luau`, `RigRetargetRules.luau` (keep its pure math API intact; only call it with `applyTranslation = false` from `AnimationDriver.luau`), `PlayerStore`, UI scripts, and `docs/GDD.md`.

## 4. Specification & Data Contracts

### 4.1 Silence HRD Warnings & Fix Skinned Boss Sinking (`AnimationDriver.luau`)
In `src/ReplicatedStorage/Core/AnimationDriver.luau`:
1. **`boneFromJoint(model: Model, rigDesc: Instance, poseName: string): Bone?`**:
   ```luau
   local candidates = RigRetargetRules.resolveHrdJointCandidates(poseName)
   if #candidates == 0 then
       return nil
   end
   ```
   Only AFTER verifying `#candidates > 0`, check `rigDesc:GetJointFromName(poseName)` (and fall back to iterating `candidates` on `(rigDesc :: any)[propName]`).
   - Result: `"HumanoidRootPart"`, `"boss1_tail"`, or any custom pose name returns `nil` immediately with **zero Studio Output warnings**.
2. **`buildRetargetedKfs(model, clipName, sourceKfs)`**:
   - Call `RigRetargetRules.computeBoneDeltaTransform(restRot, rotationFromCFrame(sourcePose.CFrame), nil, false)` (always `applyTranslation = false`) so scaled Mixamo `Bone.Transform.Position` never receives raw unscaled R15 `LowerTorso.Position` offsets.
   - Keep all rotations (`LowerTorso`, `UpperTorso`, `Head`, arms, legs), `KeyframeMarker` clones, `EasingStyle`, `EasingDirection`, `Weight`, `Loop`, and `Priority` intact.

### 4.2 Standing Boss Anti-Sink Ground Guard (`BossPoseRules.luau` + `DungeonRuntimeAdapter.luau`)
1. **Export in `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau`**:
   ```luau
   -- Returns a non-negative Y lift (>= 0) during standing/combat phases if live animated bones dip below the floor.
   -- Deadzone = 0.25 studs prevents micro-jitter; clamped to [0, standingFootOffset].
   function BossPoseRules.resolveStandingGroundCorrectionY(
       phase: string,
       standingFootOffset: number,
       liveBottomOffset: number?
   ): number
   ```
   - If `phase == "KnockedDown" or phase == "Stunned" or phase == "Dead"` -> return `0` (those phases use `resolveAnimatedGroundOffsetY`).
   - If `standingFootOffset` is non-finite or `<= 0`, or `liveBottomOffset` is `nil` or non-finite -> return `0`.
   - `local sink = liveBottomOffset - standingFootOffset`
   - If `sink <= 0.25` -> return `0`.
   - Return `math.clamp(sink, 0, standingFootOffset)`.
2. **Wire in `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`** (`updateBossTargets`, around line 2872):
   - When `not useTilt`:
     - If `boss.phase == "KnockedDown" or boss.phase == "Stunned" or boss.phase == "Dead"`, keep existing `resolveAnimatedGroundOffsetY(...)` path unchanged.
     - Else if `visual.bossModel:FindFirstChildOfClass("HumanoidRigDescription") ~= nil`, sample `liveBottomOffset` via `measureAnimatedGroundSample(visual)` and set `rootOffsetY = BossPoseRules.resolveStandingGroundCorrectionY(boss.phase, visual.bossFootOffset, liveBottomOffset)`.

### 4.3 Pure `MobCollisionRules.luau` (100% Pure Luau — ZERO Roblox Globals)
Create `src/ReplicatedStorage/Shared/Rules/MobCollisionRules.luau`:

```luau
--!strict
export type MobCircle = {
	x: number,
	z: number,
	radius: number,
}

export type PlayerCircle = {
	x: number,
	z: number,
	alive: boolean?,
}
```

Export constants:
- `MobCollisionRules.PLAYER_RADIUS = 1.35`
- `MobCollisionRules.DEFAULT_MOB_RADIUS = 1.45`
- `MobCollisionRules.MAX_SOLVER_NEIGHBORS = 8`
- `MobCollisionRules.MAX_PUSH_PER_STEP = 1.8`
- `MobCollisionRules.CLIENT_QUERY_PADDING = 6.0`
- `MobCollisionRules.CLIENT_MAX_DY = 6.5`

Export pure functions:
1. `MobCollisionRules.resolveMobCollisionRadius(explicitRadius: number?, headHitHeightStuds: number?): number`
   - If `explicitRadius` is finite and `> 0`: return `math.clamp(explicitRadius, 0.8, 4.0)`.
   - If `headHitHeightStuds` is finite and `> 0`: return `math.clamp(headHitHeightStuds * 0.55, 1.25, 2.8)` (gives ~`1.45` for standard R15 mobs of height ~2.6, larger for giant field mobs).
   - Otherwise return `DEFAULT_MOB_RADIUS` (`1.45`).
2. `MobCollisionRules.resolveMobAgainstPlayers(mobX: number, mobZ: number, mobRadius: number, players: { PlayerCircle }, playerRadius: number?): (number, number, boolean)`
   - Pure 2-pass projection of a single mob outside every alive player circle (`minDist = mobRad + pRad`, where `pRad` defaults to `PLAYER_RADIUS`).
   - Skips players with `alive == false` or non-finite coordinates.
   - If coincident (`distSq < 1e-8`), pushes deterministically along `+Z` (`nx = 0, nz = 1`).
   - Returns `(nextX, nextZ, wasPushed)`. Never mutates inputs.
3. `MobCollisionRules.resolvePlayerMobPushout(playerX: number, playerZ: number, nearbyMobs: { MobCircle }, count: number?, playerRadius: number?, allowPassThrough: boolean?): (number, number, boolean, number, number)`
   - Returns `(nextX, nextZ, wasPushed, normalX, normalZ)` where `(normalX, normalZ)` is the unit outward normal of the deepest penetration (or `0, 0` when not pushed).
   - If `allowPassThrough == true` or non-finite `playerX`/`playerZ` or empty list -> returns `(playerX, playerZ, false, 0, 0)`.
   - Processes up to `math.min(count or #nearbyMobs, MAX_SOLVER_NEIGHBORS)` valid circles over **2 passes**, projecting `(nextX, nextZ)` radially outside `circle.radius + pRad`.
   - Clamps total displacement `(nextX - playerX, nextZ - playerZ)` magnitude to `MAX_PUSH_PER_STEP` (`1.8` studs) so surrounded players never teleport or jitter.
   - Reuses deterministic `+Z` fallback on exact coincidence (`distSq < 1e-8`).
4. `MobCollisionRules.stripInwardVelocity(vx: number, vz: number, normalX: number, normalZ: number): (number, number)`
   - Given outward contact normal `(normalX, normalZ)`, if `dot = vx * normalX + vz * normalZ < 0`, strips only the inward component (`vx - dot * normalX, vz - dot * normalZ`) so the player glides smoothly along the mob's tangent instead of sticking.
   - Safe against non-finite inputs or zero normal.

### 4.4 Server Integration (`FieldMobDomain.luau`)
In `src/ServerScriptService/Server/Domain/FieldMobDomain.luau`:
- Require `MobCollisionRules` via the existing `rulesFolder` / relative Lune require pattern.
- Inside `stepSwarm(...)`, right after `separateAlive(nextSwarm.mobs)` and before `clampAliveMob(mob, layout)`:
  - Collect `eligiblePlayers` (`{ x, z, alive = true }` for players where `isEligible(player, layout)` is true — at most 4 entries).
  - If `#eligiblePlayers > 0`, for each alive `mob`:
    - Resolve `mobRadius = MobCollisionRules.resolveMobCollisionRadius(nil, if monster ~= nil then monster.headHitHeightStuds else nil)` (ensure `mobRadius + PLAYER_RADIUS` stays comfortably below melee `attackRange`, which is `>= 6.0` in `MobWeaponDataSheet`, AND for legacy synthetic tests with tiny `attackRange` clamp `mobRadius` to `math.min(mobRadius, math.max(0.8, profile.attackRange - MobCollisionRules.PLAYER_RADIUS - 0.5))` so melee mobs can always reach attack range!).
    - Call `mob.x, mob.z = MobCollisionRules.resolveMobAgainstPlayers(mob.x, mob.z, mobRadius, eligiblePlayers)`.
  - Then run `clampAliveMob(mob, layout)` as before.

### 4.5 Client Integration (`CombatController.client.luau` + `FieldMobController.client.luau`)
1. **`CombatController.client.luau`** (around line 3073 in `RenderStepped`):
   - Track `local shownDodging = false` (or reuse attribute update guard):
     ```luau
     local isDodging = fsmState.phase == "Dodging"
     if isDodging ~= shownDodging then
         shownDodging = isDodging
         player:SetAttribute("CombatDodging", isDodging)
     end
     ```
   - Reset `player:SetAttribute("CombatDodging", false)` on cleanup if needed.
2. **`FieldMobController.client.luau`**:
   - Require `MobCollisionRules`.
   - Pre-allocate a fixed reusable table of `MobCollisionRules.MAX_SOLVER_NEIGHBORS` (`8`) circle records at module top (`nearbyMobCircles`, plus `nearbyMobDistSq`) — **zero per-frame table allocations**.
   - Pre-compute `mobCollisionRadiusByMonsterId[monsterId]` once at startup from `dungeonData.monstersById[monsterId]` via `MobCollisionRules.resolveMobCollisionRadius(nil, monster.headHitHeightStuds)`.
   - Inside `renderMobs(dt)`:
     - Fetch local player's alive `Humanoid` and non-anchored `HumanoidRootPart` (`playerRoot`).
     - Reset `nearbyCount = 0`.
     - As the existing `for mobId, history in histories` loop processes each alive mob (`pose.state ~= "Dead" and pose.hpRatio > 0`), if `playerRoot ~= nil`:
       - Compute `dx = pose.x - playerPos.X`, `dz = pose.z - playerPos.Z`, `dy = math.abs(pose.y - playerPos.Y)`.
       - If `dy <= MobCollisionRules.CLIENT_MAX_DY` and `math.abs(dx) <= 8` and `math.abs(dz) <= 8`:
         - Insert into `nearbyMobCircles` (if `nearbyCount < 8`, append; else replace the farthest entry in `nearbyMobCircles` only when `dx*dx + dz*dz < farthestDistSq` — keeps the 8 closest mobs in $O(1)$ without sorting or allocating!).
     - Right after `BulkMoveTo`:
       - If `playerRoot ~= nil and nearbyCount > 0`:
         - `local allowPassThrough = player:GetAttribute("CombatDodging") == true`
         - Call `local nextX, nextZ, pushed, nx, nz = MobCollisionRules.resolvePlayerMobPushout(playerPos.X, playerPos.Z, nearbyMobCircles, nearbyCount, MobCollisionRules.PLAYER_RADIUS, allowPassThrough)`
         - If `pushed`:
           - Shift XZ only (never modify Y or rotation): `playerRoot.CFrame = playerRoot.CFrame + Vector3.new(nextX - playerPos.X, 0, nextZ - playerPos.Z)`
           - Strip inward velocity:
             ```luau
             local vel = playerRoot.AssemblyLinearVelocity
             local vx, vz = MobCollisionRules.stripInwardVelocity(vel.X, vel.Z, nx, nz)
             playerRoot.AssemblyLinearVelocity = Vector3.new(vx, vel.Y, vz)
             ```

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/MobCollisionRules.spec.luau`:
  - `resolveMobCollisionRadius` handles explicit radius, height-derived radius, clamps, and nil/NaN/negative inputs.
  - `resolveMobAgainstPlayers` keeps a mob strictly outside `mobRadius + playerRadius` for 1 player and 4 simultaneous players, skips dead players, handles exact coincidence deterministically, and never mutates inputs.
  - `resolvePlayerMobPushout` pushes a walking player smoothly outside 1 mob and a ring of 8 mobs, clamps total displacement to `MAX_PUSH_PER_STEP`, returns unit outward contact normal, honors `allowPassThrough = true` (dodge escape), ignores entries beyond `count` / `MAX_SOLVER_NEIGHBORS`, and handles NaN/Inf safely.
  - `stripInwardVelocity` removes inward velocity while preserving tangential slide and leaving outward velocity untouched.
- [ ] `tests/unit/BossPoseAndFeel.spec.luau`:
  - Tests `BossPoseRules.resolveStandingGroundCorrectionY` for standing phases (`Idle`, `Telegraph`, `Active`, `Recovery`, `Flinch`, `PartBreak`) with deadzone (`<= 0.25` -> `0`), sink lift (`> 0.25` -> clamped lift), CC/Dead phases (`0`), and non-finite inputs (`0`).
- [ ] `tests/sim/FieldSwarmScale.spec.luau`:
  - Extends the 120-mob swarm simulation with **4 concurrent players** verifying that after stepping, **0 alive mobs penetrate inside any player's collision circle** (`dist >= minDist - 0.05`) while melee mobs still land attacks cleanly at `AttackRange`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-048.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
