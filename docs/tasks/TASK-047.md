# TASK-047: Fix Stage Prefab Mirroring Wipe, HumanoidRigDescription Boss KFS Retargeting, and Startup Warning Noise

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(all three bugs are isolated with exact line references, pure-Luau change-of-basis retargeting math, and explicit Lune unit-test assertions below)*
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: TODO
- **Pillar**: Infra / BossAction / HackAndSlash (Phase 4.8 — Post-Cutover Studio Bugfixes)

## 1. Goal (1-2 sentences)
Fix the three post-`TASK-046` Studio issues reported during playtesting: (1) `PrefabRegistry.init()` immediately destroying mirrored `Stage1/`, `UserWeapon/`, and `MonsterWeapon/` folders (causing field mobs to fall back to square whitebox Parts), (2) `Stage1/Boss` (`HumanoidRigDescription` + Mixamo `mixamorig:*` `Bone`s) failing to animate with Studio-local R15 `LocalMonsterKFS.Boss_AshWyvern_*` clips, and (3) noisy startup warnings for auto-handled `Tail` break parts, auto-created `VFX_Origin`/`UI_Overhead` attachments, and auto-normalized `CanCollide = true` on `Boss`/`FieldMob` prefabs.

## 2. Root-Cause Diagnosis (Verified Against Live Repo & Studio Place)
1. **Field Mobs Rendering as Square Whitebox Parts (`PrefabRegistry.luau:430`)**:
   - `ensureMirrorSubfolder()` tags `ReplicatedStorage.Prefabs.Stage1`, `UserWeapon`, and `MonsterWeapon` with `PrefabRegistryMirror = true`, and records them in `mirroredFolders`.
   - Immediately afterward at line 430, `removeStaleMirrors(mirrorFolder, mirroredNames)` runs — `mirroredNames` only contains root-level `Model`/`BasePart` names, NOT subfolder names — so line 175 **`Destroy()`s `Stage1`, `UserWeapon`, and `MonsterWeapon` right after creating them!**
   - Client `FieldMobController.client.luau` therefore receives `nil` from `adoptPrefab("Stage1/Normal1")` and falls back to `buildWhitebox(...)`.
2. **Boss (`Stage1/Boss`) Not Playing Previous `Boss_AshWyvern_*` Animations**:
   - `ReplicatedStorage.LocalMonsterKFS.Boss_AshWyvern_*` are Studio-local R15 `KeyframeSequence`s (`Pose` names: `HumanoidRootPart`, `LowerTorso`, `UpperTorso`, `Head`, `LeftUpperArm`, ...) **without `AnimationRigData`** (`ReplicatedStorage.Animations.Boss.*` currently have empty `AnimationId = ""`).
   - When `KeyframeSequenceProvider:RegisterKeyframeSequence()` registers a raw `KeyframeSequence` lacking `AnimationRigData`, Roblox's `Animator` performs direct `Pose.Name == Bone.Name` matching instead of Adaptive Animation retargeting.
   - `Stage1/Boss` uses Mixamo `Bone` names (`mixamorig:Hips`, `mixamorig:Spine`, `mixamorig:LeftArm`, ...) mapped via `HumanoidRigDescription`, so 0 poses match and the boss stays frozen in bind pose.
3. **Noisy Startup Warnings (`PrefabRegistry:245`, `DungeonRuntimeAdapter:776`)**:
   - `Stage1/Boss` has `Tail` by name (matched automatically at runtime by `DungeonRuntimeAdapter`, but not recognized in `PrefabContractRules.validateBossParts`).
   - `VFX_Origin` and `UI_Overhead` are auto-created at runtime by `DungeonRuntimeAdapter` and `FieldMobController` when absent, yet both `PrefabContractRules` and `DungeonRuntimeAdapter.warnMissing` warn about them.
   - `CanCollide = true` on `Boss`/`FieldMob` imported meshes (`tripo_node_d4306e76`, `Tail`, `UpperTorso`, `LowerTorso`) is already forced to `false` by `PrefabRegistry.clone()` and `FieldMobController.adoptPrefab()`.

## 3. Scope & Files
### Create — Pure Rules (`--!strict`, ZERO Roblox globals)
- `src/ReplicatedStorage/Shared/Rules/RigRetargetRules.luau`
- `tests/unit/RigRetargetRules.spec.luau`

### Modify
- `src/ReplicatedStorage/Shared/Rules/PrefabContractRules.luau`
- `src/ServerScriptService/Server/Core/PrefabRegistry.luau`
- `src/ReplicatedStorage/Core/AnimationDriver.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau`
- `tests/unit/PrefabContractRules.spec.luau`

### Out of Scope (Do NOT touch)
- Excel data sheets (`src/ReplicatedStorage/Shared/Table/*.xlsx` / `.txt`) and localization CSV (`src/localization/WildHunter.csv`).
- Legacy `.rbxmx` files under `src/ServerStorage/Prefabs/`.
- `Server/Domain/`, `PlayerStore`, `CombatController.client.luau`, `PenWorldController.client.luau`, UI scripts, and `docs/GDD.md`.

## 4. Specification & Data Contracts

### 4.1 Pure Mirror Stale-Child Policy & Warning Cleanup (`PrefabContractRules.luau`)
1. **Export `PrefabContractRules.shouldDestroyStaleMirror(isFolder: boolean, hasMirrorAttribute: boolean, childName: string, mirroredNames: { [string]: boolean }, mirroredFolders: { [string]: boolean }?): boolean`**:
   - Returns `false` if `hasMirrorAttribute ~= true`.
   - If `isFolder`:
     - If `mirroredFolders == nil`, returns `false` (never destroy mirror folders when only checking root model/part names).
     - Returns `mirroredFolders[childName] ~= true`.
   - If not `isFolder`:
     - Returns `mirroredNames[childName] ~= true`.
2. **Update `validateBossParts(parts, errors, warnings, skipWeakZoneWarning)`**:
   - When `skipWeakZoneWarning == true` (`HumanoidRigDescription` boss), recognize a part whose lowercased `name` is `"tail"` or `"part_tail"` as a valid auto-matched break part (`hasBreakPart = true`, `hasBreakable = true`) even if `part.breakPartId == nil`.
   - Keep all explicit `BreakPartId` / `BreakThresholdRatio` error checks unchanged when those attributes ARE present.
3. **Update `REQUIRED_ATTACHMENTS` and `CanCollide` warning check in `validatePrefabSnapshot`**:
   - Remove `"FieldMob"` and `"Boss"` from `REQUIRED_ATTACHMENTS` (keep `"Weapon"`, `"TrainingDummy"`, `"CaptureCage"`, `"Landmark"` unchanged so all existing unit tests pass!).
   - Keep `NON_COLLIDING_CATEGORIES` unchanged for runtime normalization semantics, OR split `COLLISION_WARN_CATEGORIES = { Weapon = true, MobWeapon = true, CaptureCage = true }` so `Boss` and `FieldMob` (whose imported meshes default to `CanCollide = true` and are always normalized to `false` on clone/adopt) no longer emit `Visual part '...' has CanCollide = true` warnings, while `Weapon`, `MobWeapon`, and `CaptureCage` keep their existing warning tests intact.

### 4.2 Fix Subfolder Mirror Wipe (`PrefabRegistry.luau`)
1. **Fix `removeStaleMirrors(mirrorFolder, mirroredNames, mirroredFolders?)`**:
   - Use `PrefabContractRules.shouldDestroyStaleMirror(child:IsA("Folder"), child:GetAttribute(MIRROR_ATTRIBUTE) == true, child.Name, mirroredNames, mirroredFolders)` so root cleanup at line 430 NEVER destroys `Stage<N>`, `UserWeapon`, or `MonsterWeapon` folders!
   - When cleaning `mirrorFolder` at the end of `init()`:
     - Preserve `TEMP_FOLDER_NAME` (managed separately below line 442).
     - Destroy stale root non-folder mirrors not in `mirroredNames`, and stale mirrored folders not in `mirroredFolders` (and `~= TEMP_FOLDER_NAME`).
   - Also normalize `CanCollide = false` and `CanTouch = false` on mirrored `FieldMob` / `Boss` / `MobWeapon` copies inside `mirrorInstance`? Keep `mirrorInstance` minimal (cloning + `stripScripts` is fine; `FieldMobController.adoptPrefab` already sets `CanCollide = false` on client clones).
2. **Guard `FieldMobController.client.luau` against startup replication race**:
   - In `ensureVisual` / `MobVisual`: track `isWhitebox: boolean`.
   - If `adoptPrefab(prefabName)` returned `nil` and created a whitebox fallback, do **NOT** return that whitebox to `mobPoolByMonsterId` in `releaseVisual` (destroy it on release instead), AND if `ReplicatedStorage:FindFirstChild("Prefabs")` later becomes non-nil and `findPath(prefabs, targetPath)` succeeds during `presentMob` / next spawn, replace the temporary whitebox cleanly once. (In normal operation, fixing `PrefabRegistry.luau:430` makes `Stage1/Normal1` available immediately on first spawn; this guard guarantees zero permanent whitebox lock-in even under slow client replication.)

### 4.3 Pure `RigRetargetRules.luau` (100% Pure Luau — ZERO Roblox Globals)
Create `src/ReplicatedStorage/Shared/Rules/RigRetargetRules.luau` with exact pure matrix math and R15-to-`HumanoidRigDescription` mapping:

```luau
--!strict
export type Mat3 = {
	r00: number, r01: number, r02: number,
	r10: number, r11: number, r12: number,
	r20: number, r21: number, r22: number,
}

export type Vec3 = { x: number, y: number, z: number }
```

1. **R15 Pose Name -> `HumanoidRigDescription` Joint Property Priority Map**:
   Export `RigRetargetRules.resolveHrdJointCandidates(r15PoseName: string): { string }`:
   - `"LowerTorso"` -> `{ "Root" }`
   - `"UpperTorso"` -> `{ "Waist", "Spine", "Chest" }`
   - `"Head"` -> `{ "HeadBase", "Neck" }`
   - `"LeftUpperArm"` -> `{ "LeftShoulder" }`
   - `"LeftLowerArm"` -> `{ "LeftElbow" }`
   - `"LeftHand"` -> `{ "LeftWrist" }`
   - `"RightUpperArm"` -> `{ "RightShoulder" }`
   - `"RightLowerArm"` -> `{ "RightElbow" }`
   - `"RightHand"` -> `{ "RightWrist" }`
   - `"LeftUpperLeg"` -> `{ "LeftHip" }`
   - `"LeftLowerLeg"` -> `{ "LeftKnee" }`
   - `"LeftFoot"` -> `{ "LeftAnkle" }`
   - `"RightUpperLeg"` -> `{ "RightHip" }`
   - `"RightLowerLeg"` -> `{ "RightKnee" }`
   - `"RightFoot"` -> `{ "RightAnkle" }`
   - Any other name (e.g., `"HumanoidRootPart"`, `"boss1_tail"`, `""`) -> `{}`
2. **Export `RigRetargetRules.isRootPoseName(r15PoseName: string): boolean`**:
   - Returns `true` ONLY for `"LowerTorso"` (only the pelvis/root bone receives translational offset `t_bone`; all descendant limbs apply rotation only with `(0, 0, 0)` position so limbs never detach).
3. **Export `RigRetargetRules.shouldRetargetPoseNames(kfsPoseNames: { string }, modelBoneNames: { [string]: boolean }): boolean`**:
   - Returns `false` if `modelBoneNames` is empty or `kfsPoseNames` is empty.
   - If ANY name in `kfsPoseNames` already exists in `modelBoneNames` (`modelBoneNames[name] == true`), returns `false` (the clip is already authored directly for this rig's bones — do not retarget!).
   - Otherwise returns `true` iff at least one name in `kfsPoseNames` has `#resolveHrdJointCandidates(name) > 0` (i.e. it is an R15 pose clip).
4. **Export `RigRetargetRules.computeBoneDeltaTransform(boneRestRot: Mat3, r15PoseRot: Mat3, r15PosePos: Vec3?, applyTranslation: boolean?): (Mat3, Vec3)`**:
   - Exact change-of-basis from Roblox character space into the target `Bone`'s local rest frame:
     - Since `boneRestRot` is an orthonormal 3×3 rotation matrix ($B_{\text{rest}}^{-1} = B_{\text{rest}}^T$):
       $$R_{\text{bone}} = B_{\text{rest}}^T \cdot R_{\text{char}} \cdot B_{\text{rest}}$$
       - Proof of chain exactness: for any bone chain $B_{\text{child}} = B_{\text{parent}} \cdot C_{\text{local}}$ (even with unmapped intermediate bones like `mixamorig:Spine1`, `mixamorig:Spine2`, `mixamorig:LeftShoulder`),
         $$B_{\text{parent}} (B_{\text{parent}}^T R_{\text{parent}} B_{\text{parent}}) C_{\text{local}} (B_{\text{child}}^T R_{\text{child}} B_{\text{child}}) = R_{\text{parent}} R_{\text{child}} B_{\text{child}}$$
         so world-space joint rotations match the R15 animation **identically** regardless of Mixamo/Blender bone axis orientation!
     - Translation:
       - If `applyTranslation == true` and `r15PosePos ~= nil` (with finite `x, y, z`):
         $$t_{\text{bone}} = B_{\text{rest}}^T \cdot t_{\text{char}}$$
       - Otherwise `t_bone = { x = 0, y = 0, z = 0 }`.
   - Guard non-finite inputs: if any component of `boneRestRot` or `r15PoseRot` is NaN/Inf, return identity `Mat3` and zero `Vec3`.

### 4.4 Studio Local KFS Retargeting in `AnimationDriver.luau`
Update `src/ReplicatedStorage/Core/AnimationDriver.luau`:
1. Keep published `ReplicatedStorage.Animations` (`rbxassetid://...`) playback 100% unchanged!
2. When `RunService:IsStudio()` is true and `playClip(model, clipName, opts)` resolves a Studio-local `KeyframeSequence` (`LocalMonsterKFS` / `LocalGreatswordKFS`):
   - Check if `model` has a `HumanoidRigDescription` (`rigDesc`) AND a skinned `MeshPart` containing `Bone` descendants (collect `modelBoneNames: { [string]: boolean }`).
   - Collect the `KeyframeSequence`'s `Pose` names; call `RigRetargetRules.shouldRetargetPoseNames(kfsPoseNames, modelBoneNames)`.
   - If `true`:
     - Build a deterministic rig signature string (e.g., `rootPart.Name .. ":" .. (hipsBoneName or "") .. ":" .. tostring(mappedCount)`), and look up cache key `rigSignature .. "::" .. clipName` in `retargetedKfsAnimations: { [string]: Animation }`.
     - On cache miss, build a cloned/retargeted `KeyframeSequence` for `model`:
       - Copy `Loop = sourceKfs.Loop`, `Priority = sourceKfs.Priority`, `Name = clipName`.
       - Map each R15 `Pose` name to its target `Bone` on `model`:
         - First try `pcall(function() return rigDesc:GetJointFromName(poseName) end)` (accepting only a `Bone` descendant of `model`).
         - Fallback: iterate `RigRetargetRules.resolveHrdJointCandidates(poseName)` and read `(rigDesc :: any)[propName]` (accepting only a `Bone` descendant of `model`).
       - Measure each mapped `Bone`'s bind-pose orientation relative to the model root **using `bone.WorldCFrame` (pure bind pose, NOT `TransformedWorldCFrame`!)**:
         - `local relRest = rootPart.CFrame:ToObjectSpace(bone.WorldCFrame)`
         - Extract its 3×3 rotation matrix (`relRest:GetComponents()` -> `r00..r22`).
       - For each `Keyframe` in `sourceKfs:GetKeyframes()`:
         - Create a new `Keyframe` with `Time = kf.Time`, and clone every `KeyframeMarker` child (`kf:GetMarkers()`) onto the new `Keyframe` so `Telegraph`/`HitStart`/`HitEnd`/`SFX`/`Footstep` markers fire identically!
         - Build a `Pose` tree mirroring the target `MeshPart` -> `Bone` ancestor chain (`rootPose.Name = skinnedMeshPart.Name`, `Weight = 0`), creating intermediate unmapped `Bone` `Pose`s (`CFrame = CFrame.identity`, `Weight = 0`) along ancestor chains so every mapped `Bone` sits at its exact depth under its parent `Bone`!
         - For each mapped R15 `Pose` in `kf`:
           - Extract `r15Rot` (`r00..r22`) and `r15Pos` (`x, y, z`) from `r15Pose.CFrame:GetComponents()`.
           - Call `RigRetargetRules.computeBoneDeltaTransform(boneRestRot, r15Rot, r15Pos, RigRetargetRules.isRootPoseName(r15Pose.Name))`.
           - Construct `bonePose.CFrame = CFrame.new(t.x, t.y, t.z, r.r00, r.r01, r.r02, r.r10, r.r11, r.r12, r.r20, r.r21, r.r22)`, copy `EasingStyle`, `EasingDirection`, and `Weight = r15Pose.Weight`.
       - Register the retargeted `KeyframeSequence` via `KeyframeSequenceProvider:RegisterKeyframeSequence(retargetedKfs)` -> create `Animation`, cache under `retargetedKfsAnimations[cacheKey]`, and load/play it on `model`'s `Animator`!
   - Also keep `resolveAnimation(clipName)` backward-compatible for callers that don't pass a `Model`.

### 4.5 Clean Auto-Attachment Setup in `DungeonRuntimeAdapter.luau`
In `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` (`adoptPrefab`, around lines 1122–1150):
- Replace `warnMissing(model, "VFX_Origin")` with auto-creation when absent:
  ```luau
  if model:FindFirstChild("VFX_Origin", true) == nil then
      ensureAttachment(root, "VFX_Origin", Vector3.zero)
  end
  ```
- Remove `warnMissing(model, "UI_Overhead")` (lines 1136–1139 already auto-create `UI_Overhead` if absent).
- Remove unused `warnMissing` helper if it has no remaining callers (to satisfy `selene` unused-variable lint!).

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/PrefabContractRules.spec.luau`:
  - Tests `shouldDestroyStaleMirror` for root models, mirrored folders (`Stage1`, `UserWeapon`, `MonsterWeapon`), stale folders, unmirrored children, and `mirroredFolders == nil` (proving `removeStaleMirrors(mirrorFolder, mirroredNames)` can never wipe `Stage1/` again!).
  - Tests that a `Stage1/Boss` snapshot with `hasHumanoidRigDescription = true`, `PrimaryPart = "tripo_node_d4306e76"`, a part named `"Tail"` (with NO `BreakPartId` attribute and `canCollide = true`), and NO `VFX_Origin`/`UI_Overhead` attachments passes with **`valid == true`, `0` errors, AND `0` warnings**.
  - Tests that a `Stage1/Normal1` `FieldMob` snapshot with `PrimaryPart = "HumanoidRootPart"`, `UpperTorso`/`LowerTorso` having `canCollide = true`, and NO `VFX_Origin`/`UI_Overhead` attachments passes with **`valid == true`, `0` errors, AND `0` warnings**.
  - Existing `Weapon`, `MobWeapon`, `CaptureCage`, `Landmark`, `FieldMob Humanoid` warning tests remain green.
- [ ] `tests/unit/RigRetargetRules.spec.luau`:
  - Tests `resolveHrdJointCandidates` for all 15 R15 limb/torso poses + unmapped names (`HumanoidRootPart`, `boss1_tail`, `""`).
  - Tests `shouldRetargetPoseNames`: returns `true` for R15 poses vs `mixamorig:*` bones; returns `false` when clip already uses `mixamorig:*` bone names; returns `false` on empty inputs.
  - Tests `computeBoneDeltaTransform`:
    - Identity R15 rotation -> exact identity bone rotation for arbitrary `boneRestRot` (e.g. Mixamo `-90°` Y hips, `90°` Z + `45°` X arm).
    - Mixamo `-90°` Y hips (`Right=(0,0,1), Up=(0,1,0), Back=(-1,0,0)`) + `+30°` X pitch in R15 -> verifies world-space `B_rest * R_bone` equals `R_char * B_rest` within `1e-5`!
    - Multi-bone chain (`Hips -> unmapped Spine1 -> Arm`) -> verifies composed world rotation equals `R_hips * R_arm * B_arm` within `1e-5`!
    - Translation applies ONLY when `applyTranslation == true` (`LowerTorso`) and transforms `(0, 1, -2)` accurately by `B_rest^T`; returns `(0, 0, 0)` when `applyTranslation ~= true`.
    - Non-finite (`NaN`, `math.huge`) inputs safely fall back to identity rotation + zero translation.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-047.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
