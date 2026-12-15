# TASK-069: 14-Slot Alignment, Schema v5 Migration, Data Sheets & Hybrid Stat Aggregation

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Claude Sonnet 5.5` *(justified: DataStore Schema v4 -> v5 migration, cross-module 14-slot alignment across persistence/crafting/drops/stat aggregation, and Excel/CSV content sync)*
- **Fallback Escalation**: Already at escalation tier; keep edits tightly scoped to files listed below.
- **Status**: DONE
- **Pillar**: HackAndSlash / BossAction / Infra

## 1. Goal (1-2 sentences)
Migrate WildHunter's persistence schema (`v4 -> v5`), Excel data sheets, crafting/drop rollers, and `EquipmentStatsRules` / `EquipmentSessionDomain` to the confirmed 14-slot layout (`Bracers`/`Belt`/`Charm`), storing rolled hybrid affixes on all Weapons, Armor, and Accessories while preserving 2/4 Armor Set bonuses and Target Crafting rerolls.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Core/DataConfig.luau` *(Schema v4 -> v5 migration + `ProfileAffix` validation)*
- `src/ReplicatedStorage/Shared/Table/ArmorPartDataSheet.xlsx` *(update `UpperArm -> Belt`, `LowerArm -> Bracers`, add `Tier` & `BonusDefense` columns)*
- `src/ReplicatedStorage/Shared/Table/AccessoryDataSheet.xlsx` *(add `Charm` templates + `Tier` column)*
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` *(add `BaseCritRate=0.05`, `CritRateCap=0.80`, `DefenseConstantK=250`, `EquipInventoryMaxTotal=200`)*
- `src/localization/WildHunter.csv` *(sync new Armor/Charm/Stat localization keys EN + KO via `scripts/sync-content.ps1`)*
- `src/ReplicatedStorage/Shared/Config/EquipmentTableLoader.luau`
- `src/ReplicatedStorage/Shared/Rules/CraftingRules.luau` *(Target Crafting reroll rolls `affixes` via `EquipmentAffixRules`)*
- `src/ReplicatedStorage/Shared/Rules/AccessoryDropRules.luau` *(rolls `affixes` via `EquipmentAffixRules` + supports `Charm`)*
- `src/ReplicatedStorage/Shared/Rules/EquipmentStatsRules.luau` *(aggregates 11 hybrid stats + stages + preserves 2/4 Set Bonuses)*
- `src/ServerScriptService/Server/Domain/EquipmentSessionDomain.luau`
- `src/ServerScriptService/Server/Adapters/EquipmentRuntimeAdapter.luau` *(slot validation + `maxHp` / `defense` / hybrid stat context)*
- `src/StarterPlayer/StarterPlayerScripts/Client/EquipmentHudController.client.luau` *(minimal slot-list & `SLOT_KEYS` compatibility fix ONLY: replace `UpperArm`/`LowerArm`/`EarringL`/`EarringR` with `Belt`/`Bracers`/`Earring`/`Charm`; do NOT redesign layout)*
- Update affected unit/sim tests under `tests/unit/` and `tests/sim/` (`DataConfig.spec.luau`, `CraftingRules.spec.luau`, `AccessoryDropRules.spec.luau`, `EquipmentStatsRules.spec.luau`, `EquipmentSessionDomain.spec.luau`, `tests/sim/EquipmentBuilds.spec.luau`).

### Out of Scope (Do NOT touch)
- `SkillTreeDataSheet.xlsx` / `SkillTreeRules.luau` overhaul (`TASK-070`).
- Field mob / boss equipment drop loops (`TASK-071`).
- Runtime combat/idle effect wiring for `Defense`, `Focus`, `MoveSpeed`, `EvadeDistance`, `EnergyGain`, `SkillHealBonus`, `EnclosureGoldRate`, `DummyMasteryRate` (`TASK-072`).
- `EquipmentHudController.client.luau` 14-slot UI redesign (`TASK-073` — touch only `ARMOR_SLOTS`, `ACCESSORY_EQUIP_SLOTS`, and `SLOT_KEYS` for canonical slot compatibility).
- `RigRetargetRules.luau` and `MobR15AnimFallback.luau` (their `UpperArm`/`LowerArm` tokens are R15 character limbs, NOT equipment slots).

## 3. Reference (Optional — KDS Reuse)
- Builds directly on `TASK-068` (`EquipmentAffixRules.luau`) and `docs/DATA_SCHEMA.md` (§6, §8, §17 Schema v5 Contract).

## 4. Specification & Data Contracts

### 4.1 14-Slot Canonical Names
- **Armor (8)**: `"Head" | "Shoulder" | "Torso" | "Bracers" | "Hands" | "Belt" | "Legs" | "Feet"`
  - Replaces `"UpperArm"` -> `"Belt"` and `"LowerArm"` -> `"Bracers"`.
- **Accessory Templates (4)**: `"Necklace" | "Earring" | "Ring" | "Charm"`
- **Accessory Equip Slots (5)**: `"Necklace" | "Earring" | "RingL" | "RingR" | "Charm"`
  - Replaces `"EarringL"` -> `"Earring"` and `"EarringR"` -> `"Charm"`.

### 4.2 `DataConfig.luau` Schema v5 Migration (`v4 -> v5`)
1. Add types:
   ```luau
   export type ProfileAffix = {
       statKey: string,
       value: number,
       isFixed: boolean?,
   }
   ```
   - `ProfileWeapon`, `ProfileArmor`, `ProfileAccessory` all gain `affixes: { ProfileAffix }?`.
   - `ProfileAccessory.damage`, `.hp`, `.criRate` remain optional (`number?`) for backwards-compatible inspection, with `affixes` as the primary stat carrier.
2. **Validation (`DataConfig.check`)**:
   - Use the standard dual-require pattern for `EquipmentAffixRules` (`if script then require((script.Parent.Parent.Parent.Parent :: any).ReplicatedStorage.Shared.Rules.EquipmentAffixRules) else loadModule("../../../ReplicatedStorage/Shared/Rules/EquipmentAffixRules")`) so `DataConfig` stays pure in Lune.
   - `schemaVersion == 5`.
   - `affixes`: `nil` OR dense array of `1..8` entries where `EquipmentAffixRules.isValidStatKey(entry.statKey)` is true, `value` is finite non-negative number (and integer `>= 1` for staged stats, `<= 1` for `CritRate`), and `isFixed` is `nil` or `boolean`.
   - `ARMOR_SLOT_SET` allows only the 8 new armor slots; `ACCESSORY_TEMPLATE_SET` allows `Necklace/Earring/Ring/Charm`; `ACCESSORY_EQUIP_SET` allows `Necklace/Earring/RingL/RingR/Charm`.
3. **`migrateV4ToV5(data)`** (registered in `DataConfig.migrations` with `backwardsCompatible = false`):
   - Runs `migrateV3ToV4(data)` first if needed, sets `schemaVersion = 5`.
   - Remaps every `armors[i].slot`: `"UpperArm" -> "Belt"`, `"LowerArm" -> "Bracers"`.
   - Remaps `equippedArmor`: moves key `"UpperArm"` -> `"Belt"` and `"LowerArm"` -> `"Bracers"` (dropping invalid/duplicate keys safely).
   - Remaps `equippedAccessories`: moves key `"EarringL"` -> `"Earring"`; drops key `"EarringR"` (the earring instance stays safely in `accessories` inventory).
   - Hydrates legacy `ProfileAccessory` entries that lack `affixes` into `{ { statKey = "AttackPower", value = damage }, { statKey = "MaxHP", value = hp }, { statKey = "CritRate", value = criRate } }` (omitting zero entries).
   - Legacy `ProfileWeapon` and `ProfileArmor` without `affixes` remain valid (`affixes = nil`) and resolve fixed template stats cleanly in `EquipmentStatsRules`.

### 4.3 Target Crafting & Drop Rolling (`CraftingRules` & `AccessoryDropRules`)
- Add optional `tier: number?` on `WeaponRecipe`, `ArmorRecipe`, and `AccessoryTemplate` (defaulting to `1` when omitted) so legacy callers/tests remain compatible.
- `CraftingRules.craftWeapon` & `CraftingRules.craftArmor` roll `gradeId` as before, then call `EquipmentAffixRules.rollAffixes({ slot = ..., gradeId = gradeId, tier = recipe.tier or 1, gradeStatMultById = ..., fixedBaseOverrides = ... }, rng)` and attach `affixes` to the returned `WeaponInstance` / `ArmorInstance`.
  - Keep existing `gradeStatMultById` optional so legacy callers still compile/work cleanly.
- `AccessoryDropRules.rollBossDrop` rolls `template` and `gradeId`, calls `EquipmentAffixRules.rollAffixes({ slot = template.slot, gradeId = gradeId, tier = template.tier or 1, gradeStatMultById = gradeStatMultById }, rng)`, populates `affixes`, AND mirrors rolled continuous totals (`damage`, `hp`, `criRate`) on `AccessoryInstance` for backwards-compatible UI/dismantle callers.

### 4.4 Hybrid Stat Aggregation (`EquipmentStatsRules.computeTotalStats`)
- Add optional `bonusDefense: number?` on `ArmorTemplateStats`, and optional `baseCritRate: number?`, `critRateCap: number?`, `defenseConstantK: number?` on `TotalStatsInput` (defaulting to `0.05`, `0.80`, `250`).
- Retain existing `TotalStats` fields (`damage`, `hp`, `criRate`, `partBreakMult`, `stunMult`, `critDamageAdd`, `dodgeCooldownReduceAdd`, `activeSets`) AND extend `TotalStats` with:
  ```luau
  defense: number,
  defenseDmgMult: number,
  stages: { [EquipmentAffixRules.StagedStatKey]: EquipmentAffixRules.StageSummary },
  ```
- **Resolution Rules**:
  1. For each equipped Weapon / Armor / Accessory:
     - If `item.affixes ~= nil and #item.affixes > 0`, collect its `affixes` into `EquipmentAffixRules.aggregateAffixes`.
     - Otherwise (legacy migrated weapon/armor with `affixes == nil`), synthesize fallback fixed continuous stats from `weaponTemplates` / `armorTemplates` scaled by `Grade.EquipStatMult` (`BaseDamage`, `BonusHP`, `BonusDefense`, `BonusDamage`, `BonusCriRate`) so migrated saves never drop to 0 stats!
  2. Apply 2-Set and 4-Set bonuses (`ArmorSetDataSheet`) on top of aggregated continuous stats (preserving `4+4` and `4+2+2` builds).
  3. Apply `BaseCritRate = 0.05` and hard-cap final `criRate` at `0.80` (`critRateCap`, default `0.80`) **after** adding `skillCriRateAdd` and Armor Set `CriRateAdd`.
  4. Apply `skillDamageMult` and `masteryDamageMult` via `BigNumberRules.mul` to `damage`.
  5. Compute `defenseDmgMult = EquipmentAffixRules.computeDefenseMultiplier(defense, defenseConstantK or 250)`.

### 4.5 Excel Content Sync
- Update `ArmorPartDataSheet.xlsx` (`UpperArm -> Belt`, `LowerArm -> Bracers`, add `Tier` and `BonusDefense`), `AccessoryDataSheet.xlsx` (add at least 2 `Charm` rows for Boss `101` + `Tier` column), and `ConstDataSheet.xlsx` (add the 4 new const keys).
- Ensure `WildHunter.csv` includes EN (`Source`) + KO (`ko`) entries for `Slot_Belt`, `Slot_Bracers`, `Slot_Earring`, `Slot_Charm`, plus all newly generated Armor/Charm/Stat keys.
- Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` and fill English (`Source`) + Korean (`ko`) translations in `src/localization/WildHunter.csv` for all newly generated keys, then re-run `scripts/sync-content.ps1`.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `DataConfig.spec.luau` verifies `v1->v5`, `v4->v5` slot remapping (`UpperArm->Belt`, `LowerArm->Bracers`, `EarringL->Earring`, `EarringR` unequipped without item loss), legacy accessory affix hydration, and rejection of malformed `affixes`.
- [x] `CraftingRules.spec.luau` and `AccessoryDropRules.spec.luau` verify newly crafted/dropped gear carries valid Slot-Identity `affixes` across Grades 1..5.
- [x] `EquipmentStatsRules.spec.luau` verifies 14-slot continuous + staged aggregation, `0.80` CritRate cap, `Defense` diminishing returns (`K=250`), stage clamping + excess points, AND 2/4 Armor Set bonus preservation (`4+4` and `4+2+2`).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` and `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` both exit 0 (`stylua` + `selene` + table/localization checks + all Lune tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 5.1 Completion Note (Cursor Solo, 2026-12-15)
- `verify.ps1` -> `PASS 518/518 (69 files)`; `sync-content.ps1` -> `312 keys`.
- Also touched outside the listed scope (minimal, required for correctness): `IdleSessionDomain.cloneProfile` copies `affixes`; tests `AtlasLayoutRules`, `SettingsSessionDomain`, `SchemaV4AndCarryDismantle`, `Zone1LayoutAndPreview`, `EquipmentTableLoader` updated for schema v5 / base crit 0.05 / new slot names.
- Sheet `Bonus*` columns are final per-tier values; the loader normalizes them to Tier-1 bases (`/1.5^(tier-1)`) for `fixedBaseOverrides` to avoid double tier scaling.
- `EquipInventoryMaxTotal=200` is added to `ConstDataSheet` but not enforced (no runtime consumer in scope).
- Not done by design: SkillTree key reset/refund (`TASK-070`), runtime effects for staged stats (`TASK-072`), 14-slot HUD (`TASK-073`).

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Claude Sonnet 5.5`**
```text
Read docs/tasks/TASK-069.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
After editing .xlsx/.csv files, run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1`.
Then run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, and report changed files and test summary concisely.
```
