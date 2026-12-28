# TASK-199: Hunter Level Revamp Data Sheets & Content Sync

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (verify.ps1 exit 0; 1047/1047 tests, 111 files)
- **Pillar**: Idle | HackAndSlash | BossAction

## 1. Goal (1-2 sentences)
Update WildHunter's Excel data sheets (`HunterLevel`, `FacilityUpgrade`, `Dungeon`, `Monster`, `SkillTree`, `Const`, `Sound`) and EN+KO localization to implement the Hunter Level Revamp BigNum EXP curve (`Lv.1..99`), `Pen Lv.1..15` / `Dummy Lv.1..30`, floor slot unlocks & item-level caps, recalibrated Boss HP/EXP (without MasteryMult), and `Lv.50/75` Skill Tree hubs, verified against `tests/sim/HunterLevelRevampSim.spec.luau`.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Table/HunterLevelDataSheet.xlsx` (synced `.txt`)
- `src/ReplicatedStorage/Shared/Table/FacilityUpgradeDataSheet.xlsx` (synced `.txt`)
- `src/ReplicatedStorage/Shared/Table/DungeonDataSheet.xlsx` (synced `.txt`)
- `src/ReplicatedStorage/Shared/Table/MonsterDataSheet.xlsx` (synced `.txt`)
- `src/ReplicatedStorage/Shared/Table/SkillTreeDataSheet.xlsx` (synced `.txt`)
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` (synced `.txt`)
- `src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx` (synced `.txt` — add `LevelUp` and `LevelUpMilestone` cues)
- `src/localization/WildHunter.csv` (synced `WildHunter.rojo.csv` + `LocalizationKeys.luau` via `scripts/sync-content.ps1`)
- `tests/sim/HunterLevelRevampSim.spec.luau` (extend to assert live synced `.txt` tables match the simulated curve & invariants)
- Update any existing balance/table assertions in `tests/sim/Zone1EconomyBalance.spec.luau` or table tests affected by the new values (do NOT weaken invariants; update expected constants/rows to the new SSOT).

### Out of Scope (Do NOT touch)
- Do NOT modify `src/ServerScriptService/Server/Adapters/*` or `src/StarterPlayer/*` client UI controllers (handled in `TASK-201`..`TASK-204`).
- Do NOT hand-edit generated `.txt`, `WildHunter.rojo.csv`, or `LocalizationKeys.luau` directly — always edit `.xlsx` / `WildHunter.csv` and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1`.
- Do NOT modify `default.project.json` or `ServerStorage.Prefabs`.

## 3. Reference
- Exact verified balance formulas and floor specs live in `tests/sim/HunterLevelRevampSim.spec.luau` and `docs/DATA_SCHEMA.md` (§5, §12, §14, §15).

## 4. Specification & Data Contracts
1. **`HunterLevelDataSheet.xlsx` (`Lv.1..99`)**:
   - Generate rows `1..99` using the exact 3-phase online training formula from `tests/sim/HunterLevelRevampSim.spec.luau` (`TIME_ANCHORS`: `5m=Lv5`, `10m=Lv10`, `30m=Lv18`, `1h=Lv24`, `2h=Lv30`, `6h=Lv37`, `1d=Lv50`, `1w=Lv75`, `1mo=Lv99`).
   - `RequiredExp` stored as standard Excel numbers (scientific/full float — NO 32-bit int clamp), strictly increasing (`req > prevReq`, using `>= prevReq * 1.005` past `1e15`), reaching `aa`-tier (`>= 1e17`) by `Lv.99`.
   - `BaseHP = 200 + (lv - 1) * 45`, `BaseDamage = 15 + (lv - 1) * 6`, `SkillPointsReward = 1` for all `1..99`.
2. **`FacilityUpgradeDataSheet.xlsx`**:
   - **`Pen` (`Level = 1..15`)**:
     - `PenSlots = 3 + Level` (`4..18`), `PenGoldMult = round(1.35 ^ (Level - 1), 3)` (`1.0`..`66.8`), `PenHatchSpeedMult = round(1 + 0.08 * (Level - 1), 2)` (`1.0`..`2.12`).
     - `UpgradeGoldCost`: `0` at Lv.1, scaling `~4x` per level (`100` at Lv.2 up to `~8.5e9` at Lv.15).
     - `PenPrefabName`: `PenFence_Lv1` .. `PenFence_Lv15`.
   - **`Dummy` (`Level = 1..30`)**:
     - Rename/add column `DummyExpPerHit` (keep legacy `DummyMasteryPerHit` column mirrored or `0` only if existing loaders still expect it until `TASK-200`, OR check `TableData` loaders first so `scripts/verify.ps1` stays green!).
     - `DummyExpPerHit(lv) = roundSig(10 * (2.5 ^ (lv - 1)), 3)` (`10` at Lv.1 up to `3.47e12` at Lv.30).
     - `UpgradeGoldCost`: `0` at Lv.1, scaling `~2.4x` per level (`80` at Lv.2 up to `~1.5e10` at Lv.30).
     - Add column `DummyPrefabName`: `Dummy_Lv{math.ceil(Level / 2)}` (`Dummy_Lv1`..`Dummy_Lv15`, 2 levels per visual tier).
3. **`DungeonDataSheet.xlsx` (`Floor = 1..15`)**:
   - Update `UnlockHunterLv` (now advisory recommended level): `1, 8, 14, 20, 26, 32, 38, 44, 50, 58, 66, 74, 82, 88, 94`.
   - Add column `FloorMaxItemLv`: `10, 16, 22, 28, 34, 40, 46, 52, 60, 68, 76, 84, 90, 95, 99`.
   - Add column `UnlockEquipSlot`: `B1=Head`, `B2=Torso`, `B3=Shoulder`, `B4=Hands`, `B5=Belt`, `B6=Bracers`, `B7=Legs`, `B8=Feet`, `B9=Necklace`, `B10=Earring`, `B11=RingL`, `B12=RingR`, `B13..B15=""`.
4. **`MonsterDataSheet.xlsx` (`B1F..B15F` mobs, elites & bosses)**:
   - Calibrate `Boss` (`Id = 101..115`) `BaseHP` and `BaseDamage` to match `FLOOR_SPEC` in `HunterLevelRevampSim.spec.luau` (`4,500` on B1F up to `1,520,000` on B15F) so solo Boss TTK stays `60..120s` without `MasteryMult`.
   - Scale Normal/Elite `BaseHP` and `BaseDamage` proportionally to their floor Boss (`Normal1 ≈ 2.5%`, `Normal2 ≈ 4.5%`, `Normal3 ≈ 7.5%`, `Elite ≈ 18%` of floor Boss HP; preserve Tutorial `BuffChick Id=100` gentle HP/ATK).
   - Recalibrate `HunterExp` across all 15 floors so a frontier floor run yields **`3x` Dummy EXP/s** from field packs and **`4x..5x` Dummy EXP/s** on full clear (field + elite + boss over `~180s`), using BigNum `number` values.
5. **`SkillTreeDataSheet.xlsx` (7 Hubs, 18 Nodes)**:
   - Keep existing 13 nodes (`Tier 1..5`), re-space `PosX` evenly across 7 hubs (`0.06..0.94`), and append 5 new nodes:
     - `Id=17`, `Tier=6`, `UnlockHunterLv=50`, `StatType=SpecialDamagePct`, `ValuePerRank=0.05`, `MaxRank=10`, `NodeShape=Square`
     - `Id=18`, `Tier=6`, `UnlockHunterLv=50`, `StatType=KnockdownPct`, `ValuePerRank=0.05`, `MaxRank=10`, `NodeShape=Diamond`
     - `Id=19`, `Tier=6`, `UnlockHunterLv=50`, `StatType=OverdriveDurationPct`, `ValuePerRank=0.05`, `MaxRank=10`, `NodeShape=Circle`
     - `Id=20`, `Tier=7`, `UnlockHunterLv=75`, `StatType=BossDamagePct`, `ValuePerRank=0.03`, `MaxRank=10`, `NodeShape=Diamond`
     - `Id=21`, `Tier=7`, `UnlockHunterLv=75`, `StatType=CritDamageAdd`, `ValuePerRank=0.03`, `MaxRank=10`, `NodeShape=Square`
   - Add EN + KO localization entries in `src/localization/WildHunter.csv` for all 5 new nodes and new UI keys (EXP HUD, Step-Up BM, Monthly Boost, Level-Up banner/popup, Locked Slot hints).
6. **`ConstDataSheet.xlsx` & `SoundDataSheet.xlsx`**:
   - Add `ItemLevelStatSlope = 0.075`, `MonthlyBoostDurationDays = 30`, `MonthlyBoostExpMult = 2`, `MonthlyBoostDropMult = 2`, `MonthlyBoostPriceRobux = 299`.
   - Add `LevelUp` and `LevelUpMilestone` rows in `SoundDataSheet.xlsx` (Global2D, System category, blank `AssetId` whitebox-safe until audio IDs are assigned).

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` exits 0 with zero missing localization keys.
- [ ] `tests/sim/HunterLevelRevampSim.spec.luau` loads the actual synced `.txt` sheets and passes all 5m..1mo milestone, 3x..5x hunting, slot unlock, `FloorMaxItemLv`, and 60..120s Boss TTK checks.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content checks + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-199.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` after updating Excel/CSV files, iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter HunterLevelRevamp -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-199.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
