# TASK-043: Boss `HumanoidRigDescription` Conversion, Tail-Only Part Break & `Temp` Prefab Registry

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(all Excel row updates, exact Luau types, pure rules, bone/RigidConstraint adapter touchpoints, and test updates are explicitly specified below — zero guesswork required)*
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: TODO
- **Pillar**: BossAction / Infra (Phase 4.7 — Stage A `ServerStorage.Prefabs.Temp` Verification)

## 1. Goal (1-2 sentences)
Convert the boss system from Avatar Auto-Setup (`Humanoid` + 4-part hitboxes) to Roblox's **`HumanoidRigDescription` + `AnimationController` single-skinned-mesh rig** (verified against `ServerStorage.Prefabs.Temp.Boss1`), simplify part breaks to **Tail ONLY** (removing `Head` and `Back` part breaks and their `HeadCrown`/`BackChains` VFX while preserving Tail severing, drop physics, fade-despawn, and party break rewards), and extend `PrefabRegistry` to support `ServerStorage.Prefabs.Temp` (`Boss1`, `Normal1`, `Sword1`) plus raw `BasePart`/`MeshPart` weapon prefabs.

## 2. Scope & Files
### Modify — Excel Data Sheets (edit `.xlsx` via `openpyxl`, then run `scripts/sync-content.ps1 -TablesOnly`)
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` (+ regenerated `ConstDataSheet.txt`)
  - Append 2 keys:
    - `UseTempCombatPrefabs` | `true` | `boolean` | `Use ServerStorage.Prefabs.Temp (Boss1/Normal1/Sword1) during migration test`
    - `TempSwarmTestCount` | `0` | `number` | `0 = normal DungeonDataSheet MobPool; 1..150 = Studio stress-test swarm count`
- `src/ReplicatedStorage/Shared/Table/BossPartDataSheet.xlsx` (+ regenerated `BossPartDataSheet.txt`)
  - Remove `Head`, `Back`, and `Leg` rows for Monster `101`; keep **ONLY `Tail`** as a single row (`Id = 1`, exact values in Section 4.1).
  - Leave `StunMult` and `KnockdownMult` **blank** (`""`) so `BossCombatFSM` evaluates `partsUseConditional == false` and plain skinned-body hits (`partId == nil`) still accumulate Stun and Knockdown normally!
- `src/ReplicatedStorage/Shared/Table/BossPatternDataSheet.xlsx` (+ regenerated `BossPatternDataSheet.txt`)
  - Clear `WeakenedByBrokenPart` on `LungingBite` (was `Head`) and `AshRoarSlam` (was `Back`), setting `BrokenDamageMult = 1` and `BrokenRangeMult = 1`.
  - Keep `TailSweep` `RequiredUnbrokenPart = Tail` so severing the Tail continues to disable `TailSweep`.

### Modify — Pure Rules (`--!strict`, ZERO Roblox globals)
- `src/ReplicatedStorage/Shared/Rules/PrefabContractRules.luau`
  - Add `"MobWeapon"` to `PrefabCategory` (prefix `"MobWeapon_"`, `shouldMirrorToClient("MobWeapon") == true`, non-colliding `true`, required attachments `{}` — `WeaponGrip` is optional because raw `MeshPart` weapons like `Sword1` have no attachments).
  - Extend `PrefabSnapshot` with optional rig metadata:
    - `hasHumanoidRigDescription: boolean?`
    - `hasAnimationController: boolean?`
    - `hasHumanoid: boolean?`
  - Update `validatePrefabSnapshot`:
    - When `category == "Boss"` and `snapshot.hasHumanoidRigDescription == true`: allow ANY `PrimaryPart` (e.g. `tripo_node_d4306e76` skinned `MeshPart` — do NOT emit `"PrimaryPart must be HumanoidRootPart"`), and do NOT warn about missing `"Weak"` HitZone (Tail-only boss).
    - When `category == "FieldMob"` and `snapshot.hasHumanoid == true`: emit warning `"FieldMob should not contain Humanoid (use AnimationController R15)"`.
  - Export `PrefabContractRules.resolveCombatPrefabPath(category: PrefabCategory, prefabName: string, useTempPrefabs: boolean): (string, boolean)` (exact mapping in Section 4.2).
- `src/ReplicatedStorage/Shared/Rules/VfxContractRules.luau`
  - Remove `VFX_Seal_HeadCrown` and `VFX_Seal_BackChains` from `defaultZone1VfxManifest()` (total `24` entries, `CombatHit = 7`). Keep `VFX_Seal_TailShackle` and `VFX_Boss_PartBreak`.
  - Update `resolveBossSealVfx(breakFxStyle)`: return `"VFX_Seal_TailShackle"` ONLY when `breakFxStyle == "TailShackle"`; return `nil` for `"HeadCrown"`, `"BackChains"`, `"None"`, `""`, `nil`.
- `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau`
  - Export `BossPoseRules.computeSkinnedBossTorsoHalfExtent(sizeX: number, sizeZ: number): number` (exact formula in Section 4.3).
  - Keep `shouldHideBrokenPartMesh`, `computeSeveredTailImpulse`, `computeBossCoreRadius`, `computeMultiCirclePushout`, `stripInwardVelocity`, and `resolveMultiPointCameraFadeAlpha` intact.

### Modify — Server Core & Adapters
- `src/ServerScriptService/Server/Core/PrefabRegistry.luau`
  - Support `"Temp/<Name>"` subfolder lookups in `findTemplate(prefabPath)` (splits on `"/"` to traverse `ServerStorage.Prefabs.Temp.<Name>`).
  - Support **`BasePart` / `MeshPart` templates** in addition to `Model`s (e.g., `ServerStorage.Prefabs.Temp.Sword1` or future `MobWeapon_*` MeshParts):
    - Export `PrefabRegistry.cloneInstance(prefabPath: string, category: PrefabContractRules.PrefabCategory?, options: CloneOptions?): Instance?` (normalizes both `Model` and single `BasePart` clones, stripping any `LuaSourceContainer` scripts!). Keep `PrefabRegistry.clone(...) -> Model?` backward-compatible.
  - In `init()`:
    - Mirror `Model` and `BasePart` children matching client-visible categories (including `MobWeapon_`) into `ReplicatedStorage.Prefabs`.
    - Also scan `ServerStorage.Prefabs:FindFirstChild("Temp")` (if present) and mirror its `Model` and `BasePart` children into `ReplicatedStorage.Prefabs.Temp`, stripping all `LuaSourceContainer` scripts (critical: strips `Temp.Normal1.Script`!) and marking with `MIRROR_ATTRIBUTE = true`.
  - In `buildSnapshot(model)`: populate `hasHumanoidRigDescription`, `hasAnimationController`, `hasHumanoid`.
  - In `restorePrimaryPartIfDropped(model, category)`: when `category == "Boss"` and `model:FindFirstChildOfClass("HumanoidRigDescription") ~= nil`, if `model.PrimaryPart == nil`, assign the first `MeshPart` containing a `Bone` (or first `BasePart`).
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
  - Read `UseTempCombatPrefabs` boolean from `ConstDataSheet` (default `false`).
  - In `buildBoss`: resolve prefab path via `PrefabContractRules.resolveCombatPrefabPath("Boss", monster.prefabName, useTempCombatPrefabs)` (`"Temp/Boss1"` when `true`), clone via `PrefabRegistry.clone(resolvedPath, "Boss")`.
  - **Upgrade `adoptPrefab` for `HumanoidRigDescription` + `AnimationController` Bosses (`Boss1`)**:
    1. Resolve `root`: `model:FindFirstChild("HumanoidRootPart", true)` -> fallback `model.PrimaryPart` -> fallback first `MeshPart` containing a `Bone` -> fallback whitebox.
    2. Detect `rigDesc = model:FindFirstChildOfClass("HumanoidRigDescription")` and `animCtrl = model:FindFirstChildWhichIsA("AnimationController")`.
    3. **CRITICAL — Normalize GLB/Tripo `PivotOffset`**: Set `root.PivotOffset = CFrame.identity` and `model.PrimaryPart = root` BEFORE measuring bounds or placing, so Tripo's `-90° X` `PivotOffset` NEVER tips `Boss1` flat on its face!
    4. **CRITICAL — Do NOT inject `Humanoid`**: Only call `addHumanoid(model)` when `rigDesc == nil and animCtrl == nil` (legacy R15 Avatar Setup or whitebox). When `rigDesc ~= nil or animCtrl ~= nil`, ensure an `AnimationController` -> `Animator` exists and NEVER add a `Humanoid` (adding a `Humanoid` would hijack `AnimationDriver.findController` and break `HumanoidRigDescription` playback!).
    5. Update `hasRigJoints(model)`: return `true` if `HumanoidRigDescription` or `Bone` or `AnimationConstraint` or `Motor6D` exists.
    6. **CRITICAL — Skinned Primary Mesh Visibility & Hit Query**: If `root.Transparency < 0.99` (skinned body `MeshPart` like `tripo_node_d4306e76`), set `root.CanQuery = true`, `root.CanCollide = false`, and call `rememberBody(visual, root)` so death corpse fade and respawn restore work on the boss mesh AND player blade sweeps/box overlaps detect body hits!
    7. **Tail Binding & `RigidConstraint` Preservation**:
       - When matching parts for `config.breakPartId == "Tail"`: first match `BasePart` descendants with `GetAttribute("BreakPartId") == "Tail"`; if none found, fallback to `BasePart` descendants named `"Tail"` or `"Part_Tail"` (matching `Boss1.tripo_node_d4306e76.Tail` automatically without requiring manual Studio attributes!).
       - Add `hasValidJoint(model, part)` checking `Motor6D` OR `RigidConstraint` (`Enabled == true`, valid `Attachment0` & `Attachment1` inside `model` — note `Attachment0` on `Boss1.Tail.RigidConstraint` is the `Bone` `mixamorig:Hips`, which is a valid `Attachment` subclass in Roblox!). Preserve existing `RigidConstraint` and do NOT replace it with a `Motor6D`!
    8. **CRITICAL — `Present.stripSeveredClone` `RigidConstraint` Fix**:
       - Destroy any `descendant:IsA("Constraint")` (covers `RigidConstraint`, `WeldConstraint`, `BallSocketConstraint`, etc.) in addition to `JointInstance` so the cloned `SeveredTail` detaches cleanly from `mixamorig:Hips`, launches via `computeSeveredTailImpulse`, lands on the floor, and fades/destroys after `SEVERED_TAIL_LIFETIME_SEC` (`12s`, fading over last `2s`)!
    9. **Remove Head & Back Part-Break VFX & Layout**:
       - Change `C.PART_ORDER = { "Tail" }`.
       - Delete `buildHeadCrown`, `buildBackChains`, `CROWN_SPIN_RAD_PER_SEC`, `spinWeld`/`spinBase` rotation logic, and `Part_Head`/`Part_Back`/`Part_LegL`/`Part_LegR` entries from `BREAK_LAYOUT` (keep ONLY `Part_Tail` in whitebox `BREAK_LAYOUT` and ONLY `buildTailShackle` in `attachBreakFx`!).
    10. **Skinned Mesh Core Radius & Live Bone Grounding**:
        - In `measureTorsoHalfExtent(model)`: if `LowerTorso`/`UpperTorso`/`Torso` are absent and `rigDesc ~= nil`, return `BossPoseRules.computeSkinnedBossTorsoHalfExtent(root.Size.X, root.Size.Z)`.
        - In `measureLyingHalfHeight(model, bodyBoxSize, footOffset)`: works automatically via `bodyBoxSize` fallback (clamped `[0.5, footOffset]`).
        - In `measureAnimatedGroundSample(visual)`: when `visual.coreBodyParts` is empty and `bossModel` has a `HumanoidRigDescription`, read `Root` (`Hips` `Bone`), `LeftAnkle`, `RightAnkle`, `Chest` (`Bone.TransformedWorldCFrame`) to compute `liveBottomOffset`, `coreBottomOffset`, and `isCollapsed` (`BossPoseRules.isTorsoCollapsed(hipsBone.TransformedWorldCFrame.UpVector.Y)`).
    11. Set `model:SetAttribute("IsBoss", true)` on both prefab and whitebox bosses.

### Modify — Client Controllers
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau`
  - Change `local PART_ORDER = { "Head", "Back", "Tail" }` to `local PART_ORDER = { "Tail" }` so the Boss HUD part-break strip displays ONLY `Tail`.
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
  - In `findLiveBoss`: match any `Model` under `floorModel` where `child:GetAttribute("IsBoss") == true` OR `child.Name == "Boss_AshWyvern"` (instead of hardcoding only `"Boss_AshWyvern"`).
  - Cache `bossRigDesc: HumanoidRigDescription?` alongside `bossUpperTorso` / `bossHead` inside `collectBossFadeParts` / `resetBossCameraFade`.
  - In `updateBossCameraFade` and `applyBossSoftBody`: when `bossUpperTorso` or `bossHead` `BasePart` is nil and `bossRigDesc ~= nil`, read `bossRigDesc.Chest` and `bossRigDesc.HeadBase` (`if bone ~= nil and bone:IsA("Bone") then pos = bone.TransformedWorldCFrame.Position`) using safe default radii (`torso = math.clamp(coreRadius * 0.85, 3.0, 5.2)`, `head = 2.6`) so multi-circle barrier and 100% camera fade work identically on `HumanoidRigDescription` bosses!

### Modify — Tests (Update for Tail-Only Boss, 24-Entry VFX Manifest & `HumanoidRigDescription` Contract)
- `tests/unit/DungeonTableLoader.spec.luau`: assert Monster `101` has `1` part (`Tail`, `StunMult == nil`, `KnockdownMult == nil`, `BreakFxStyle == "TailShackle"`), and `LungingBite`/`AshRoarSlam` have `weakenedByBrokenPart == ""`.
- `tests/unit/PrefabContractRules.spec.luau`: add tests for `HumanoidRigDescription` boss (non-`HumanoidRootPart` `PrimaryPart`, no Weak zone warning), `MobWeapon` category + mirror policy, `FieldMob` `hasHumanoid` warning, and `resolveCombatPrefabPath`.
- `tests/unit/VfxContractRules.spec.luau`: update manifest count `26 -> 24`, `CombatHit` `9 -> 7`, remove `VFX_Seal_HeadCrown` & `VFX_Seal_BackChains`, assert `resolveBossSealVfx("HeadCrown") == nil` and `resolveBossSealVfx("BackChains") == nil`.
- `tests/unit/BossPoseAndFeel.spec.luau`: add tests for `computeSkinnedBossTorsoHalfExtent`.
- `tests/unit/Zone1LayoutAndPreview.spec.luau`: assert `#preview.partBreakRewards == 1` and `preview.partBreakRewards[1].partId == "Tail"`.
- `tests/unit/DungeonRuntimeDomain.spec.luau`, `tests/sim/BossTimelines.spec.luau`, `tests/sim/BossClashSim.spec.luau`, `tests/sim/BossPartCombatSim.spec.luau`: update real-sheet boss part assertions from `Head`/`Back`/`Leg` to `Tail` + plain body (`partId = nil`) Stun/Knockdown accumulation (keep synthetic 4-part FSM rule tests inside `BossPartCombatSim` using inline synthetic part tables if desired so `BossCombatFSM` conditional code stays covered!).

### Out of Scope (Do NOT touch)
- `MobWeaponDataSheet.xlsx`, `FieldMobDomain.luau`, `FieldMobController.client.luau`, `MobMotionCodec.luau`, `MobMotionBuffer.luau` (handled in `TASK-044` and `TASK-045`).
- `MonsterDataSheet.xlsx` (extended in `TASK-044`).
- `SoundManager.luau`, `SoundDataSheet.xlsx`, `WildHunter.csv`, `ReplicatedFirst/`.

## 3. Reference (Optional — KDS Reuse)
- None required; builds directly on WildHunter's `DungeonRuntimeAdapter`, `PrefabRegistry`, and `BossPoseRules`.

## 4. Specification & Data Contracts

### 4.1 Excel Sheet Updates
#### A. `BossPartDataSheet.xlsx` (Monster `101` — Tail ONLY)
| `Id` | `MonsterId` | `BreakPartId` | `HitZone` | `HitZoneMult` | `BreakThresholdRatio` | `BreakRewardItemId` | `BreakRewardCount` | `BrokenHitZoneMult` | `StunMult` | `KnockdownMult` | `PartBreakFlinchSec` | `BreakFxStyle` | `BreakRewardDrops` |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| `1` | `101` | `Tail` | `Normal` | `1.1` | `0.25` | `102` | `2` | `1.1` | *(blank)* | *(blank)* | `2.5` | `TailShackle` | `102:2-2:1.0` |

#### B. `BossPatternDataSheet.xlsx` (Clear removed Head/Back weakening only)
- Row `3` (`LungingBite`): `WeakenedByBrokenPart = ""`, `BrokenDamageMult = 1`, `BrokenRangeMult = 1`.
- Row `4` (`AshRoarSlam`): `WeakenedByBrokenPart = ""`, `BrokenDamageMult = 1`, `BrokenRangeMult = 1`.
- Row `2` (`TailSweep`): keep `RequiredUnbrokenPart = "Tail"`.

#### C. `ConstDataSheet.xlsx` (Append 2 rows)
| `Key` | `Value` | `Type` | `Desc` |
|---|---|---|---|
| `UseTempCombatPrefabs` | `true` | `boolean` | `Use ServerStorage.Prefabs.Temp (Boss1/Normal1/Sword1) during migration test` |
| `TempSwarmTestCount` | `0` | `number` | `0 = normal DungeonDataSheet MobPool; 1..150 = Studio stress-test swarm count` |

### 4.2 `PrefabContractRules.luau` Additions
```luau
export type PrefabCategory =
	"Weapon"
	| "MobWeapon"
	| "TrainingDummy"
	| "PenFence"
	| "CaptureCage"
	| "FieldMob"
	| "Boss"
	| "Landmark"
	| "PlayerPlot"

export type PrefabSnapshot = {
	prefabName: string,
	hasPrimaryPart: boolean,
	primaryPartName: string?,
	attachmentNames: { [string]: boolean },
	parts: { PartSnapshot },
	hasHumanoidRigDescription: boolean?,
	hasAnimationController: boolean?,
	hasHumanoid: boolean?,
}

-- Maps combat categories to Temp/<Name> while useTempPrefabs == true:
--   Boss      -> ("Temp/Boss1", true)
--   FieldMob  -> ("Temp/Normal1", true)
--   MobWeapon -> ("Temp/Sword1", true)
-- Any other category or useTempPrefabs ~= true returns (trimmed prefabName, false).
function PrefabContractRules.resolveCombatPrefabPath(
	category: PrefabCategory,
	prefabName: string,
	useTempPrefabs: boolean?
): (string, boolean)
```

### 4.3 `BossPoseRules.luau` Addition
```luau
-- Computes horizontal torso half-extent for a single-MeshPart HumanoidRigDescription boss.
-- Uses min(sizeX, sizeZ) * 0.65 (avoiding T-pose arm span inflation on X), clamped to [1.8, 5.0].
-- Returns nil if sizeX or sizeZ is non-finite or <= 0.
function BossPoseRules.computeSkinnedBossTorsoHalfExtent(sizeX: number, sizeZ: number): number?
```

### 4.4 Edge Cases to Handle
1. **Tripo GLB `-90° X` `PivotOffset`**: `Boss1.tripo_node_d4306e76` has `CFrame.Rotation = Identity` and `PivotOffset.Rotation = -90° X`. Resetting `root.PivotOffset = CFrame.identity` before `placeBoss` prevents tipping the boss horizontally.
2. **Stun & Knockdown Without Head/Leg Rows**: Because `BossPartDataSheet` has `StunMult = ""` and `KnockdownMult = ""` on `Tail`, `BossCombatFSM`'s `partsUseConditional` returns `false`, so hitting the skinned body (`partId = nil`) continues building both Stun and Knockdown cleanly.
3. **Severed Tail Detachment on `RigidConstraint`**: `Boss1.tripo_node_d4306e76.Tail` is held to `mixamorig:Hips` (`Bone`) by a `RigidConstraint`. `stripSeveredClone` MUST destroy all `Constraint` descendants (`descendant:IsA("Constraint")`) so the cloned `SeveredTail` detaches, flies outward, falls to the floor, and fades/despawns cleanly.
4. **Boss Respawn Restoration**: When the boss respawns after death or arena reset, `Tail` (`entry.part.Transparency = entry.baseTransparency`, `entry.part.CanQuery = true`, `entry.wasBroken = false`, `TailShackle` re-shown) and the skinned body `root` (`entry.part.Transparency = entry.baseTransparency`) both restore cleanly without re-cloning.
5. **Local-register limit**: `DungeonRuntimeAdapter.luau` and `CombatController.client.luau` are large modules — pack any new helper variables into existing tables (`C`, `Present`, state tables) to stay well under Luau's 200 local-register limit.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `BossPartDataSheet.xlsx/.txt` has ONLY `Tail` for Monster `101` (`StunMult`/`KnockdownMult` blank), `BossPatternDataSheet.xlsx/.txt` has cleared Head/Back weakening, and `ConstDataSheet.xlsx/.txt` has `UseTempCombatPrefabs = true` and `TempSwarmTestCount = 0`.
- [ ] `VfxContractRules.luau` removes `VFX_Seal_HeadCrown` and `VFX_Seal_BackChains` (24 total entries) and `DungeonRuntimeAdapter.luau` removes `buildHeadCrown` / `buildBackChains`.
- [ ] `PrefabContractRules.luau` and `PrefabRegistry.luau` support `HumanoidRigDescription` bosses, `MobWeapon` category, `BasePart` templates, and `Temp/` folder lookup + client mirroring (stripping scripts).
- [ ] `DungeonRuntimeAdapter.luau` adopts `Temp/Boss1` (`HumanoidRigDescription` + `AnimationController`, no injected `Humanoid`, `PivotOffset` normalized, skinned `root` in `bodyParts` + `CanQuery = true`, `Tail` `RigidConstraint` preserved and stripped on `SeveredTail` clone).
- [ ] `DungeonHudController.client.luau` shows only `Tail` in the part-break strip, and `CombatController.client.luau` supports `IsBoss` lookup + `HumanoidRigDescription` bone positions for barrier & camera fade.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `sync_tables --check` + `sync_localization --check` + all `lune` tests).

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-043.md and implement strictly within its Scope & Files and Data Contracts.
Edit the 3 Excel workbooks (.xlsx) via Python openpyxl and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` (never hand-edit .txt files).
Do NOT modify anything listed under Out of Scope (MobWeaponDataSheet, FieldMobDomain, FieldMobController, MobMotionCodec, MonsterDataSheet, Sound/Localization/ReplicatedFirst).
Pay special attention to the Boss1 HumanoidRigDescription edge cases in Section 4.4 (PivotOffset reset, no Humanoid injection, root in bodyParts + CanQuery=true, preserving Tail RigidConstraint while stripping Constraint on SeveredTail clone, and keeping under Luau's 200 local-register limit).
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
