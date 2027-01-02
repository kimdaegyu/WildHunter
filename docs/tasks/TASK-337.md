# TASK-337: Bind the five weapon sets and their R15 clips

- **Owner**: Cursor (Grok 4.7 High)
- **Recommended Model**: Cursor (Grok 4.7 High)
- **Status**: DONE (scripts/verify.ps1 exit 0, 1548/1548)
- **Pillar**: HackAndSlash
- **Prerequisites**: TASK-336 DONE

## 1. Goal
Activate new profiles through authored spreadsheets after pooling. Preserve published fallbacks.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Table/MobWeaponDataSheet.xlsx`
- `src/ReplicatedStorage/Shared/Table/MobWeaponDataSheet.txt`
- `src/ReplicatedStorage/Shared/Rules/AnimationContractRules.luau`
- `tests/unit/AnimationContractRules.spec.luau`
- `tests/unit/DungeonTableLoader.spec.luau`
- `tests/unit/MobWeaponTableLoader.spec.luau`
- `tests/unit/FieldMobDomain.spec.luau`
- `docs/DATA_SCHEMA.md`
### Out of Scope (Do NOT touch)
No stage composition yet. Never invent animation IDs, publish assets or change boss rigs. No edits to generated files by hand. Keep saves, boss combat, prefab Rojo ownership, and existing uncommitted changes intact. No new modes.

## 3. Reference
See docs/ARCHITECTURE.md and docs/ASSET_SPEC.md. docs/kds-index.md checked, use the existing WildHunter implementations.

## 4. Specification & Data Contracts
Use content-pipeline and asset-integration-spec. Verify TASK-330 and 332 assets via docs/ASSET_SPEC.md. Each row below lists Id / Code / PrefabName / AttackMode / AttackRange / cooldown / duration / HitTimingSec / radius / full angle / speed / maxRange / shot suffix / clip suffix.
1 keep Sword_Basic untouched.
2 keep Sword_Heavy ID/code and existing numbers, change model to DumbbellHammer and clip to Slam.
   Preserve the legacy 130-degree single-target sword test with an explicit pre-binding sword fixture. Add a loaded row 2 test for the committed frontal hammer slam (front and side hit once, rear misses). Keep the charge regressions intact. Do not change server combat behavior.
3 keep Wand_Bolt ID/code and existing numbers, change model to ProteinWand and shot to ShotProtein, retain Ranged.
4 Kettle_Lob Kettlebell Lob 28 3.2 1.10 0.60 5 0 32 32 ShotKettlebell Throw
5 Spear_Thrust BarbellSpear Melee 11 2.1 0.84 0.43 2 32 0 0 - Thrust
6 Crossbow_Bolt WristCrossbow Projectile 32 2.6 0.95 0.40 1.0 0 58 42 ShotBolt Shoot
7 Spear_Charge BarbellSpear Melee 11 2.8 1.24 0.60 2 32 0 0 - Charge (same approach group as 5).
- Full shot paths MonsterWeapon/<suffix>, clips Mob_R15_Attack_<suffix>. Hand uses WeaponGrip. Keep fallback grip columns valid. No additional asset IDs needed in Studio. Treat Lob like Projectile for ranged fallback. Mirror authored clip markers only. Update documented rows and invoke powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] Loaded profiles have matching clips, full paths, numeric ranges and radius. Existing custom pools keep weapon 3 straight. Assert missing clip fallback for Lob. Review generated diff limited to this table.
- [x] Full scripts/verify.ps1 exits 0. Keep Studio play checks separate.

## 6. Handoff Prompt (Copy & Paste)
```text
Select Cursor (Grok 4.7 High). Read docs/tasks/TASK-337.md and AGENTS.md. Implement only this ticket after its prerequisites. Respect Out of Scope. No CLI delegation, no push, no routine HANDOFF edits.
Run powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter DungeonTableLoader -SkipContentCheck then powershell -ExecutionPolicy Bypass -File scripts/verify.ps1.
Only mark DONE after exit 0 and acceptance. Report changed files, totals and pending checks. Stop before next ticket.
```
