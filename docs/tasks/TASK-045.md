# TASK-045: Lightweight Humanoid-less R15 Field Mob Runtime, Weapon Mounting, R15 Animations (`Idle`/`Move`/`Attack`), Pooled Projectiles & `BulkMoveTo` Optimization

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(all runtime contracts, R15 rig/weapon mounting math, yaw alignment, BulkMoveTo batching, LOD gating, pooling, and procedural Studio R15 KeyframeSequence pose specs are explicitly defined below)*
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: TODO
- **Pillar**: HackAndSlash (Phase 4.7 — Stage A 100+ R15 Field Mob Runtime & `Temp.Normal1`/`Temp.Sword1` Verification)

## 1. Goal (1-2 sentences)
Wire the `TASK-044` 100+ field-mob engine into Roblox server & client adapters so **Humanoid-less R15 field mobs** (`ServerStorage.Prefabs.Temp.Normal1`) spawn without `Humanoid` overhead, equip their Excel-configured weapons (`Temp.Sword1`), play crisp R15 `Idle`/`Move`/`Attack` animations via `AnimationController.Animator`, fire pooled projectiles, and render **100+ simultaneous mobs** smoothly using `Workspace:BulkMoveTo`, model/projectile pooling, chunked `UnreliableRemoteEvent` packets, and 3-tier distance LOD.

## 2. Scope & Files
### Create — Studio R15 Animation Fallback (`--!strict`)
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/MobR15AnimFallback.luau`
  - Client helper that guarantees standard R15 animations (`Mob_R15_Idle`, `Mob_R15_Move`, `Mob_R15_Attack_Melee`, `Mob_R15_Attack_Ranged`) play immediately on Humanoid-less R15 rigs (`Temp.Normal1`) in Roblox Studio (`RunService:IsStudio()`):
    - On `init()`, checks if each of the 4 clip names already resolves to a valid `Animation` (in `ReplicatedStorage.Animations` or `ReplicatedStorage.LocalMonsterKFS`).
    - For any clip missing an uploaded `AnimationId` / `KeyframeSequence` in Studio, builds a clean R15 `KeyframeSequence` (using standard R15 joint names: `HumanoidRootPart -> LowerTorso -> UpperTorso -> Head / LeftUpperArm -> LeftLowerArm / RightUpperArm -> RightLowerArm / LeftUpperLeg -> LeftLowerLeg / RightUpperLeg -> RightLowerLeg`), parents it into `ReplicatedStorage.LocalMonsterKFS` (creating the folder if absent on client), and lets `AnimationDriver.resolveAnimation` register it once via `KeyframeSequenceProvider:RegisterKeyframeSequence`!
    - In live published games (`not RunService:IsStudio()`), does nothing (live games use uploaded `AnimationId`s in `ReplicatedStorage/Animations/FieldMobs.model.json`).

### Modify — Animation Manifest & Pure Rules (`--!strict`, ZERO Roblox globals in `Rules/`)
- `src/ReplicatedStorage/Animations/FieldMobs.model.json`
  - Append 4 shared R15 `Animation` slots (`AnimationId: ""`): `Mob_R15_Idle`, `Mob_R15_Move`, `Mob_R15_Attack_Melee`, `Mob_R15_Attack_Ranged` (preserve all 15 existing `Mob_*` slots).
- `src/ReplicatedStorage/Shared/Rules/AnimationContractRules.luau`
  - Add `"_Move"` to `LOOP_CLIP_SUFFIXES` so `shouldLoopClip("Mob_R15_Move") == true`.
  - Export `AnimationContractRules.resolveMobClipCandidates(prefabName: string, state: string, isMoving: boolean, overrides: MobAnimOverrides?, attackMode: string?): { string }` (exact priority order in Section 4.1).

### Modify — Server Adapter
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
  - Pass `mobWeapons = TableData.rows("MobWeaponDataSheet")` into `DungeonTableLoader.build(...)`.
  - In `ensureFieldChannels()`: also ensure `mobProjectileEvent = ensureRemote(folder, RemoteNames.MobProjectileEvent)`.
  - In `ensureSwarm(floorNumber)`:
    - When `data.tempSwarmTestCount > 0` (set in `ConstDataSheet.xlsx` for 100+ mob Studio stress testing), build a mixed melee + projectile test pool of size `math.clamp(math.floor(data.tempSwarmTestCount), 1, 150)` split across Monster `1` (45% fast sword), Monster `2` (30% heavy sword), and Monster `3` (25% ranged projectile) via `FieldMobDomain.createCustomSwarm(...)`!
    - When `data.tempSwarmTestCount == 0` (default), use `FieldMobDomain.createFloorSwarm(floorCfg, data)` unchanged.
  - In `stepFieldSwarm(floorNumber, dt)`:
    - Capture all 3 returns: `local nextSwarm, mobAttacks, projectileEvents = FieldMobDomain.stepSwarm(...)`.
    - When `#projectileEvents > 0` and `mobProjectileEvent ~= nil`, send a **single batched table** `{ floor = floorNumber, events = projectileEvents }` once per floor tick to players on `floorNumber` (never fire per-projectile RemoteEvents!).
  - In `broadcastMobMotion(floorNumber)`:
    - Encode via `MobMotionCodec.encodeChunked(floorNumber, Workspace:GetServerTimeNow(), FieldMobDomain.toMotionEntries(swarm, os.clock(), 0.6))` and send each chunk (`<= 856` bytes) over `mobMotionEvent:FireClient(player, chunk)` so 100+ mobs NEVER exceed Roblox's 900-byte `UnreliableRemoteEvent` hard limit!

### Modify — Client Controllers
- `src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau`
  - Call `MobR15AnimFallback.init()` once at startup.
  - Pass `mobWeapons = TableData.rows("MobWeaponDataSheet")` into `DungeonTableLoader.build(...)`, cache `combatProfileByMonsterId[monsterId]` via `DungeonTableLoader.resolveMobCombatProfile(...)`, and read `useTempCombatPrefabs = dungeonData.useTempCombatPrefabs`.
  - **Humanoid-less R15 Prefab Adoption (`adoptPrefab`)**:
    - Resolve prefab path via `PrefabContractRules.resolveCombatPrefabPath("FieldMob", prefabName, useTempCombatPrefabs)` (`"Temp/Normal1"` -> `ReplicatedStorage.Prefabs.Temp.Normal1` when `true`, else `ReplicatedStorage.Prefabs[prefabName]`).
    - Clone, strip any `Humanoid` or `LuaSourceContainer` if present, ensure `AnimationController` + `Animator` exist, keep ONLY `HumanoidRootPart` `Anchored = true` (`CanCollide = false`, `CanQuery = false`, `CanTouch = false`), and set all other `BasePart`s `Anchored = false`, `CanCollide = false`, `CanQuery = false`, `CanTouch = false`, `Massless = true`.
    - Measure `footOffset` once per template (`root.Position.Y - bodyMinY`, fallback `3.0`).
  - **Mob Weapon Mounting (`mountMobWeapon`)**:
    - Resolve weapon prefab via `PrefabContractRules.resolveCombatPrefabPath("MobWeapon", profile.weaponPrefabName, useTempCombatPrefabs)` (`"Temp/Sword1"` when `true`, else `ReplicatedStorage.Prefabs[profile.weaponPrefabName]`).
    - Support BOTH `BasePart` / `MeshPart` templates (like `Temp.Sword1`!) and `Model` templates!
    - Force `Anchored = false`, `CanCollide = false`, `CanQuery = false`, `CanTouch = false`, `Massless = true`, `CastShadow = false` on all weapon parts.
    - Weld to `RightHand`:
      1. If weapon contains an `Attachment` named `"WeaponGrip"` (or `"Grip"`): align to `RightHand.RightGripAttachment` (or `RightHand` identity) via a `Weld` (`C0 = handAtt.CFrame`, `C1 = weaponAtt.CFrame`).
      2. Else (raw `MeshPart` like `Temp.Sword1`): parse `profile.gripOffsetPos` & `profile.gripOffsetRotDeg` via `FieldMobLodRules.parseVec3Csv(...)`, and attach via `Weld` (`Part0 = rightHand`, `Part1 = weaponPrimary`, `C0 = CFrame.new(px, py, pz) * CFrame.Angles(math.rad(rx), math.rad(ry), math.rad(rz))`, `C1 = CFrame.identity`)!
      3. For multi-part `Model` weapons, `WeldConstraint` secondary parts to `weaponPrimary`.
  - **100+ Mob High-Performance Render Loop**:
    - **Model Pool (`mobPoolByMonsterId`)**: Recycle dead/floor-cleared rigs into a pool (hidden at `Y = -5000`, `AnimationDriver.stop(model)`, `billboard.Enabled = false`, `Alive = false`) instead of `Destroy()`/`Clone()`.
    - **Single Batch `Workspace:BulkMoveTo`**: Collect `moveRoots: { BasePart }` and `moveCFrames: { CFrame }` across all visible mobs due for update this frame and call `Workspace:BulkMoveTo(moveRoots, moveCFrames, Enum.BulkMoveMode.FireCFrameChanged)` ONCE per frame! (NEVER call `model:PivotTo()` inside `renderMobs`!)
    - **CRITICAL — R15 Facing Yaw Fix**: `FieldMobDomain` encodes `yawRad = math.atan2(dx, dz)`. Because Roblox R15 faces local `-Z` (`CFrame.Angles(0, yaw, 0).LookVector = (-sin yaw, 0, -cos yaw)`), orient each mob root with **`CFrame.Angles(0, pose.yawRad + math.pi, 0)`** and root Y via **`FieldMobLodRules.resolveMobRootY(pose.y, visual.footOffset)`** so R15 mobs face directly toward players and stand flush on the deck!
    - **Zero Per-Frame Part Property Spam**: Never write `.Size` on rigged R15 models! Track `visual.isVisible: boolean` and `visual.isFlashing: boolean` and update part `Transparency` / `Color` ONLY when those flags actually change!
    - **3-Tier Distance LOD (`FieldMobLodRules`)**:
      - Compute horizontal distance to local player root (or camera) once per mob.
      - Gate root `BulkMoveTo` updates with `FieldMobLodRules.shouldStepFrame(frameIndex, mobId, lod.moveStride)`.
      - When `not lod.animate`: call `AnimationDriver.stop(visual.model)` once (track `visual.animPaused = true`) to save Animator CPU on far mobs!
      - Toggle `visual.billboard.Enabled = lod.showBillboard`.
    - **`attackSeq`-Synced R15 Attack Animation**:
      - Track `visual.lastAttackSeq: number` and `visual.lastAnimState: string`.
      - When `pose.state == "Attack"` and `pose.attackSeq ~= visual.lastAttackSeq`: update `visual.lastAttackSeq = pose.attackSeq` and call `playMobClip(visual, "Attack", false, true, profile.attackDurationSec)` with `restart = true` and `targetDurationSec = profile.attackDurationSec` so every sword swing / projectile cast animates once in lockstep with `MobWeaponDataSheet.xlsx`!
      - When `pose.state ~= "Attack"` (or attack clip finished): transition cleanly between `Move` (`pose.state == "Chase"`) and `Idle` (`pose.state == "Idle"`).
  - **Pooled Client Projectile Renderer**:
    - Listen to `RemoteNames.MobProjectileEvent`.
    - Maintain a pool of up to `128` lightweight projectile `Part`s (Sphere/Bolt `Anchored = true`, `CanCollide = false`, `CanQuery = false`, `CanTouch = false`, `CastShadow = false`, `Material = Enum.Material.Neon`, tinted by `profile.projectileColorHex`, or cloned from `ProjectilePrefabName` if present).
    - On `"Spawn"`: activate pooled projectile with `(x, y, z, vx, vz, expiresAt)`.
    - On `"Hit"` / `"Expire"`: park projectile back in pool (`Y = -5000`).
    - On `RenderStepped`: advance all active projectiles (`pos += vel * dt`) and move them in a **single `Workspace:BulkMoveTo(projParts, projCFrames, Enum.BulkMoveMode.FireCFrameChanged)`** call!
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau`
  - Ensure Pen companion prefabs also resolve `Temp/Normal1` when `UseTempCombatPrefabs == true`, strip any stray `Humanoid` / `Script`, and resolve `Mob_R15_Idle` / `Mob_R15_Move` via `AnimationContractRules.resolveMobClipCandidates` so Pen roaming works cleanly with Humanoid-less R15 units too.

### Modify — Tests
- `tests/unit/AnimationContractRules.spec.luau`: add unit tests for `shouldLoopClip("Mob_R15_Move") == true` and `resolveMobClipCandidates` (explicit `.xlsx` overrides, melee vs projectile attack mode, fallback order).

### Out of Scope (Do NOT touch)
- Any `.xlsx` or `.txt` files (all sheets were updated in `TASK-043` and `TASK-044`).
- Boss combat/rendering logic (`adoptPrefab` for bosses, `BossCombatFSM`, `BossPoseRules`).
- `CombatController.client.luau`, `SoundManager.luau`, `VfxManager.luau`, `WildHunter.csv`.

## 3. Reference (Optional — KDS Reuse)
- Concept from `docs/kds-index.md`: `UnitMotionController` anchored-root `HumanoidRootPart` + unanchored `Motor6D` R15 limbs driven via `AnimationController` without `Humanoid`.

## 4. Specification & Data Contracts

### 4.1 `AnimationContractRules.resolveMobClipCandidates`
```luau
export type MobAnimOverrides = {
	idleAnimClip: string?,
	moveAnimClip: string?,
	attackAnimClip: string?,
}

-- Returns priority-ordered unique clip names for a field mob:
--   * state == "Attack" | "Attacking":
--       1. overrides.attackAnimClip (if non-empty)
--       2. prefabName .. "_Attack_01"
--       3. if attackMode == "Projectile" then "Mob_R15_Attack_Ranged" else "Mob_R15_Attack_Melee"
--   * state == "Chase" | "Return" | "Walk" or isMoving == true:
--       1. overrides.moveAnimClip (if non-empty)
--       2. prefabName .. "_Walk"
--       3. "Mob_R15_Move"
--   * state == "Dead" | "Death":
--       1. prefabName .. "_Death"
--   * state == "Hit" | "Hitstun":
--       1. prefabName .. "_Hit"
--   * default ("Idle"):
--       1. overrides.idleAnimClip (if non-empty)
--       2. prefabName .. "_Idle"
--       3. "Mob_R15_Idle"
function AnimationContractRules.resolveMobClipCandidates(
	prefabName: string,
	state: string,
	isMoving: boolean,
	overrides: MobAnimOverrides?,
	attackMode: string?
): { string }
```

### 4.2 Studio Procedural R15 Clips (`MobR15AnimFallback.luau`)
Build 4 clean R15 `KeyframeSequence` clips (standard `Pose` tree under `Keyframe`: `HumanoidRootPart -> LowerTorso -> { UpperTorso -> { Head, LeftUpperArm -> LeftLowerArm, RightUpperArm -> RightLowerArm }, LeftUpperLeg -> LeftLowerLeg, RightUpperLeg -> RightLowerLeg }`):
1. **`Mob_R15_Idle`** (`Loop = true`, `Priority = Idle`, `1.2s`): gentle breathing bob on `UpperTorso` (`±3°` pitch), slight combat guard raise on `RightUpperArm`/`RightLowerArm` holding the sword forward-ready.
2. **`Mob_R15_Move`** (`Loop = true`, `Priority = Movement`, `0.64s`): 2-step brisk run/walk stride (`LeftUpperLeg`/`RightUpperLeg` `±34°` swing, knees `LeftLowerLeg`/`RightLowerLeg` bending `-35°` on back-swing, opposite arm swing, `UpperTorso` slight forward lean `-8°`).
3. **`Mob_R15_Attack_Melee`** (`Loop = false`, `Priority = Action`, `0.72s`):
   - `t = 0.00`: combat ready
   - `t = 0.24` (windup): raise `RightUpperArm` overhead (`+145° X`, `+18° Z`), twist `UpperTorso` right (`-22° Y`)
   - `t = 0.36` (cleave hit — aligns with `HitTimingSec = 0.34`!): slash down-across (`RightUpperArm` `+25° X`, `-32° Z`, `UpperTorso` `+26° Y`)
   - `t = 0.72`: return to ready
4. **`Mob_R15_Attack_Ranged`** (`Loop = false`, `Priority = Action`, `0.80s`):
   - `t = 0.00`: ready
   - `t = 0.28` (aim/charge): pull `RightUpperArm` back & raise weapon forward (`+95° X`)
   - `t = 0.40` (fire — aligns with `HitTimingSec = 0.40`!): snap thrust forward (`RightUpperArm` `+110° X`, `UpperTorso` lean forward `-12° X`)
   - `t = 0.80`: return to ready

### 4.3 Edge Cases to Handle
1. **100+ Mob Local-Register & Frame Budget**: Reuse `moveRoots`, `moveCFrames`, `projParts`, `projCFrames` tables via `table.clear(...)` every `RenderStepped` (zero per-frame array allocation!). Never call `GetDescendants()` per frame.
2. **Weapon Attachment Safety**: If a mob model lacks `RightHand` (e.g. whitebox fallback), skip weapon mounting cleanly without error.
3. **Chunked Packet Floor Switch**: When switching floors (or returning to Lobby), immediately release all active mob visuals and all active projectiles back to their pools (or hide them at `Y = -5000`) and clear `histories` so stale chunks from the old floor are rejected by `packetFloor ~= syncFloor`.
4. **Dead Mob Cleanup**: When a mob enters `Dead` state (or disappears from motion packets after the `0.6s` grace window), stop its `AnimationController` track, disable its `BillboardGui`, and park its root at `Y = -5000` via pool release.
5. **No `Humanoid` Leak**: Even if a future prefab accidentally contains a `Humanoid` or stray test `Script`, `adoptPrefab` strips them so 100+ mobs remain strictly `AnimationController`-only.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `FieldMobs.model.json` includes `Mob_R15_Idle`, `Mob_R15_Move`, `Mob_R15_Attack_Melee`, `Mob_R15_Attack_Ranged`.
- [ ] `AnimationContractRules.luau` and `AnimationContractRules.spec.luau` cover `_Move` looping and `resolveMobClipCandidates`.
- [ ] `DungeonRuntimeAdapter.luau` passes `MobWeaponDataSheet`, supports `TempSwarmTestCount` (`1..150`), broadcasts chunked motion buffers (`<= 856` bytes), and sends batched `MobProjectileEvent`.
- [ ] `FieldMobController.client.luau` adopts Humanoid-less R15 rigs (`Temp/Normal1`), mounts `MobWeaponDataSheet` weapons (`Temp/Sword1` with exact `RightHand` offset or `WeaponGrip`), uses pooled models + pooled projectiles + `Workspace:BulkMoveTo` + `FieldMobLodRules` + `attackSeq` attack restart + `pose.yawRad + math.pi` facing.
- [ ] `MobR15AnimFallback.luau` generates and registers Studio-only R15 `Idle`/`Move`/`Attack_Melee`/`Attack_Ranged` `KeyframeSequence`s cleanly.
- [ ] `PenWorldController.client.luau` cleanly supports Humanoid-less R15 + `Temp/Normal1` when `UseTempCombatPrefabs == true`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-045.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (Excel/.txt files, Boss combat/adapter logic, CombatController, SoundManager, VfxManager, or WildHunter.csv).
Pay special attention to:
1. R15 mob facing in FieldMobController: use `CFrame.Angles(0, pose.yawRad + math.pi, 0)` because FieldMobDomain computes `atan2(dx, dz)` while R15 faces `-Z`.
2. 100+ mob performance: use Workspace:BulkMoveTo once per frame for all active mob roots and once per frame for all active projectiles, reuse cleared scratch tables, never write `.Size` on R15 rigs, and gate updates/animators/billboards via FieldMobLodRules.
3. Temp.Sword1 has no WeaponGrip attachment, so mount it to RightHand using MobWeaponDataSheet GripOffsetPos/GripOffsetRotDeg (with WeaponGrip attachment priority for future prefabs).
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
