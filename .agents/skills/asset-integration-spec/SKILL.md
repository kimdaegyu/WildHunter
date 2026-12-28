---
name: asset-integration-spec
description: >-
  Enforce Tripo 3D model hierarchy, Attachment/HitZone/BreakPart attributes,
  and NoCapMoCap Keyframe Marker bindings so WildHunter combat code and external
  assets integrate cleanly without hardcoded timings.
---

# Asset Integration Spec (Tripo + NoCapMoCap)

Use this skill whenever adding a new monster, boss, weapon, capture cage, companion model, or combat animation to WildHunter.

## Procedure
1. **Load Contract**: Read `docs/ASSET_SPEC.md` before writing any model/animation binding code or prefab checklist.
2. **Tripo 3D Asset Checklist**:
   - Confirm `PrimaryPart = HumanoidRootPart` and non-colliding visual meshes (`CanCollide = false`).
   - Verify required Attachments (`WeaponGrip`, `HitboxStart`, `HitboxEnd`, `VFX_Origin`, `UI_Overhead`).
   - For Monster Hunter boss parts, define `HitZone`, `HitZoneMult`, `BreakPartId`, and `BreakThresholdRatio` attributes and match IDs in `src/ReplicatedStorage/Shared/Config/`.
3. **Animation Rig & Keyframe Marker Checklist (CRITICAL)**:
   - **Verify Target Rig Type First**:
     - **Player Characters & Field Normal Mobs**: Standard **R15** (`Motor6D` limbs) — standard R15 `AnimationId` plays directly.
     - **Dungeon Bosses**: **Skinned `MeshPart` + `Bone` (`mixamorig:*`) + `HumanoidRigDescription` + `AnimationController(Animator)`**.
     - **Boss Retarget Rule**: Never ship a Boss R15 animation with `HasARD = false` (missing `AnimationRigData`) as production-ready — skinned bosses will stand **completely frozen** on Live servers (and in Studio unless `KeyframeSequence` is also in `ReplicatedStorage.LocalMonsterKFS`). Always include `AnimationRigData` when publishing Boss animations and verify playback on a real `HumanoidRigDescription` boss rig (e.g. `Stage2/Boss`).
   - Follow `<EntityType>_<EntityId>_<Action>_<Variant>` naming.
   - Bind gameplay logic strictly to standard Keyframe Markers (`Telegraph`, `HitStart`, `HitEnd`, `IFrameStart`, `IFrameEnd`, `ComboWindow`, `DodgeCancel`, `SFX`).
   - Mirror marker timestamps into the pure config table in `Shared/Config/` so Lune tests can simulate hitboxes, dodge windows, and DPS offline.
4. **Adapter Validation**:
   - In Roblox Adapters, assert/warn gracefully if a prefab lacks a required Attachment or Marker so Studio smoke tests immediately report exact missing asset setup.
