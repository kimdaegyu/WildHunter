# TASK-102: 12-Stat Slot Matrix v2, 0/0/1/2/3 Grade Affixes, Combat Staged Max Lv.5 & BM Charm Mythic x2

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: HackAndSlash

## 1. Goal (1-2 sentences)
Update WildHunter's pure-Luau equipment stat, affix-rolling, catalog-loading, and drop/craft probability rules to match the finalized v2 matrix (`docs/Equipment_Slot_Stat_Matrix.xlsx`): 12 stats (including Charm-exclusive `MythicDropDouble`), `1 Fixed + 3 Random` slot symmetry across all 13 drop slots, `0/0/1/2/3` grade random affix counts, Combat Staged `Max Lv.5` (3/5 per-level scaling), and BM-exclusive Legendary-fixed `Charm` exclusion from drop pools.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/EquipmentAffixRules.luau`
- `src/ReplicatedStorage/Shared/Config/EquipmentTableLoader.luau`
- `src/ReplicatedStorage/Shared/Rules/AccessoryDropRules.luau`
- `src/ReplicatedStorage/Shared/Rules/EquipmentDropRules.luau`
- `src/ReplicatedStorage/Shared/Rules/CraftingRules.luau`
- `src/ReplicatedStorage/Shared/Rules/EquipmentStatsRules.luau`
- `src/ServerScriptService/Server/Domain/EquipmentSessionDomain.luau` *(pass `mythicDoubleActive` on target craft and exclude `Charm`/`isShopOnly` from drops/craft if applicable)*
- `src/ServerScriptService/Server/Domain/CombatSessionDomain.luau` *(pass attacker/participant `mythicDoubleActive` into field/boss gear drops if wired there)*
- `tests/unit/EquipmentAffixRules.spec.luau`
- `tests/unit/EquipmentTableLoader.spec.luau`
- `tests/unit/AccessoryDropRules.spec.luau`
- `tests/unit/EquipmentDropRules.spec.luau`
- `tests/unit/CraftingRules.spec.luau`
- `tests/unit/EquipmentStatsRules.spec.luau`
- `tests/sim/EquipmentBuilds.spec.luau`
- `tests/sim/DiabloFarmingBalance.spec.luau`
- `tests/sim/Zone1EconomyBalance.spec.luau` *(allow `IsShopOnly = TRUE` Charm rows with `SourceBossId = 0`, `DropWeight = 0`, `GradeWeights = 4:100`)*
- `tests/unit/Zone1LayoutAndPreview.spec.luau` *(boss drop preview lists only droppable accessories, excluding BM-exclusive `Charm` rows `3007`..`3008`)*

### Out of Scope (Do NOT touch)
- Client HUD / UI controllers (`StarterPlayerScripts/Client/*`) — handled in `TASK-103` & `TASK-104`.
- Excel `.xlsx` / `.txt` data sheets and `WildHunter.csv` — already updated and synced by Antigravity.
- DataStore schema version or `PlayerStore` persistence code.
- Roblox Studio MCP commands.

## 3. Reference (Optional — KDS Reuse)
- SSOT design specs: `docs/Equipment_Slot_Stat_Matrix.xlsx`, `docs/GDD.md` (Sections 4.1 & 5.0), `docs/DATA_SCHEMA.md` (Section 8).

## 4. Specification & Data Contracts

### 4.1 `EquipmentAffixRules.luau` — Exact 12-Stat & Grade Contracts
- **Types**:
  ```luau
  export type ContinuousStatKey = "AttackPower" | "CritRate" | "MaxHP" | "Defense"
  export type StagedStatKey =
      "Focus"
      | "MoveSpeed"
      | "EvadeDistance"
      | "EnergyGain"
      | "SkillHealBonus"
      | "EnclosureGoldRate"
      | "DummyMasteryRate"
      | "MythicDropDouble"
  ```
- **`STAGE_SPECS` (Combat 5 expanded `Max Lv.3 -> Max Lv.5` with `3/5` per-level scaling; Production 2 unchanged; Drop 1 added)**:
  - `Focus = { maxLevel = 5, effects = { 0.06, 0.12, 0.18, 0.24, 0.30 } }`
    - `FOCUS_DUAL_BLADES_GAUGE = { 0.09, 0.18, 0.27, 0.36, 0.45 }`
  - `MoveSpeed = { maxLevel = 5, effects = { 0.036, 0.072, 0.108, 0.144, 0.18 } }`
  - `EvadeDistance = { maxLevel = 5, effects = { 0.09, 0.18, 0.27, 0.36, 0.45 } }`
  - `EnergyGain = { maxLevel = 5, effects = { 0.09, 0.18, 0.27, 0.36, 0.45 } }`
  - `SkillHealBonus = { maxLevel = 5, effects = { 0.12, 0.24, 0.36, 0.48, 0.60 } }`
  - `EnclosureGoldRate = { maxLevel = 5, effects = { 0.10, 0.20, 0.30, 0.40, 0.50 } }`
  - `DummyMasteryRate = { maxLevel = 5, effects = { 0.10, 0.20, 0.30, 0.40, 0.50 } }`
  - `MythicDropDouble = { maxLevel = 1, effects = { 2.0 } }`
- **`GRADE_PROFILES` (`0 / 0 / 1 / 2 / 3` random affixes)**:
  - `1 (Common)`: `randomAffixCount = 0`, `combatStagedPoints = 0`, `productionStagedPoints = 0`, `continuousGradeMult = 1.0`
  - `2 (Rare)`: `randomAffixCount = 0`, `combatStagedPoints = 0`, `productionStagedPoints = 0`, `continuousGradeMult = 1.35`
  - `3 (Epic)`: `randomAffixCount = 1`, `combatStagedPoints = 1`, `productionStagedPoints = 1`, `continuousGradeMult = 1.85`
  - `4 (Legendary)`: `randomAffixCount = 2`, `combatStagedPoints = 2`, `productionStagedPoints = 2`, `continuousGradeMult = 2.75`
  - `5 (Mythic)`: `randomAffixCount = 3`, `combatStagedPoints = 2`, `productionStagedPoints = 2`, `continuousGradeMult = 4.5`
- **`SLOT_IDENTITY` (Exact v2 Matrix — all 13 standard slots have 1 Fixed + 3 Random; Charm has 3 Fixed + 0 Random)**:
  - `Weapon`: `fixed = { "AttackPower" }`, `random = { "CritRate", "Focus", "EnergyGain" }`
  - `Head`: `fixed = { "MaxHP" }`, `random = { "Defense", "EnergyGain", "SkillHealBonus" }`
  - `Shoulder`: `fixed = { "MaxHP" }`, `random = { "Defense", "EvadeDistance", "EnergyGain" }`
  - `Torso`: `fixed = { "MaxHP" }`, `random = { "Defense", "EvadeDistance", "SkillHealBonus" }`
  - `Bracers`: `fixed = { "MaxHP" }`, `random = { "Defense", "Focus", "EnergyGain" }`
  - `Hands`: `fixed = { "MaxHP" }`, `random = { "Defense", "Focus", "SkillHealBonus" }`
  - `Belt`: `fixed = { "MaxHP" }`, `random = { "Defense", "MoveSpeed", "SkillHealBonus" }`
  - `Legs`: `fixed = { "MaxHP" }`, `random = { "Defense", "MoveSpeed", "EvadeDistance" }`
  - `Feet`: `fixed = { "MaxHP" }`, `random = { "Defense", "MoveSpeed", "EvadeDistance" }`
  - `Necklace`: `fixed = { "AttackPower" }`, `random = { "CritRate", "EnclosureGoldRate", "DummyMasteryRate" }`
  - `Earring`: `fixed = { "AttackPower" }`, `random = { "CritRate", "EnclosureGoldRate", "DummyMasteryRate" }`
  - `Ring`: `fixed = { "AttackPower" }`, `random = { "CritRate", "EnclosureGoldRate", "DummyMasteryRate" }`
  - `Charm`: `fixed = { "EnclosureGoldRate", "DummyMasteryRate", "MythicDropDouble" }`, `random = {}`
- **Charm Fixed Instantiation Rule (`rollAffixes` when `slot == "Charm"`)**:
  - Always returns fixed deterministic affixes (ignoring `gradeId` randomness; Charm is always Legendary `gradeId = 4` in catalog/shop):
    `{ { statKey = "EnclosureGoldRate", value = 2, isFixed = true }, { statKey = "DummyMasteryRate", value = 2, isFixed = true }, { statKey = "MythicDropDouble", value = 1, isFixed = true } }`.
  - Provide helper `EquipmentAffixRules.createCharmAffixes(): { AffixEntry }`.
- **New Pure Weight Modifier (`MythicDropDouble`)**:
  ```luau
  function EquipmentAffixRules.applyMythicDoubleWeights(
      entries: { { id: number, weight: number } },
      mythicDoubleActive: boolean?
  ): { { id: number, weight: number } }
  ```
  - Rules:
    1. Never mutate input `entries`; always return a fresh array copy.
    2. If `mythicDoubleActive ~= true`, return the shallow copy unchanged.
    3. Find entry with `id == 5` (Mythic, weight `w5`) and entry with `id == 1` (Common, weight `w1`).
    4. If `w5` exists and `w5 > 0`:
       - `delta = if w1 ~= nil and w1 > 0 then math.min(w5, w1) else 0`
       - New `w5' = w5 + delta`, new `w1' = w1 - delta` (total weight sum stays 100% invariant; `w1'` never goes below `0`).
       - Edge case: if `w1 == nil` or `w1 <= 0`, `delta = 0` (no mutation / no NaN / no negative weight).

### 4.2 `EquipmentTableLoader.luau` — Shop-Only Charm Parsing
- Extend `AccessoryDropRules.AccessoryTemplate` / `EquipmentTableLoader.AccessoryCatalogEntry` with optional fields:
  ```luau
  isShopOnly: boolean?,
  vfxEffectId: string?,
  ```
- In `parseAccessory(row)`:
  - Parse `IsShopOnly` (`string.upper(row.IsShopOnly) == "TRUE"` or `slot == "Charm"` fallback if omitted -> `false` for non-Charm).
  - Parse `VfxEffectId` (trimmed string, default `""`).
  - When `isShopOnly == true`: allow `sourceBossId == 0` and `dropWeight == 0` so `3007` and `3008` load cleanly into `accessoriesById` and `accessoryTemplates` for BM Shop granting & equipped stat resolution.
  - When `isShopOnly == false`: keep existing validation (`sourceBossId >= 1` and `dropWeight > 0`).
  - For `ArmorPartDataSheet` fixed base overrides: ensure `MaxHP` fixed base override comes from `BonusHP` on all 8 armor slots (matching the new fixed `MaxHP` across all 8 armor parts).

### 4.3 Drop & Craft Exclusion of Charm + `mythicDoubleActive` Wiring
- **`AccessoryDropRules.rollBossDrop`**:
  - Skip any template where `template.slot == "Charm"` or `template.isShopOnly == true` or `template.dropWeight <= 0`.
  - Accept optional 6th parameter `mythicDoubleActive: boolean?` (backwards-compatible) and pass `template.gradeWeights` through `EquipmentAffixRules.applyMythicDoubleWeights(..., mythicDoubleActive)` before rolling `gradeId`.
- **`EquipmentDropRules.rollDrop`**:
  - Add optional `mythicDoubleActive: boolean?` to `DropRollInput`.
  - Exclude any accessory template where `template.slot == "Charm"` or `template.isShopOnly == true` or `template.dropWeight <= 0`.
  - Apply `EquipmentAffixRules.applyMythicDoubleWeights` to the field/boss grade weight table after MagicFind adjustment (so Mythic probability doubles and the exact increase is deducted from Common).
- **`CraftingRules.craftWeapon` & `CraftingRules.craftArmor`**:
  - Accept optional `mythicDoubleActive: boolean?` parameter (after `rng`, backwards-compatible) and apply `EquipmentAffixRules.applyMythicDoubleWeights` to `craftGradeWeights` before rolling `gradeId`.
- **`EquipmentStatsRules.luau`**:
  - Ensure `stages` map includes `MythicDropDouble` (`maxLevel = 1`).
  - Add helper `EquipmentStatsRules.hasMythicDropDouble(totalStats: TotalStats?): boolean` returning `true` when `stages.MythicDropDouble.effectiveLevel >= 1`.
- **`EquipmentSessionDomain.luau` / `CombatSessionDomain.luau`**:
  - When rolling crafted gear or field/boss drops for a player, read `hasMythicDropDouble(playerTotalStats)` and pass `mythicDoubleActive` into `CraftingRules` / `EquipmentDropRules` / `AccessoryDropRules`.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] Unit tests verify all 13 drop slots roll `1 Fixed + 0/0/1/2/3 Random` for Grades 1..5 respectively, with zero duplicates on Mythic (3/3 pool match).
- [ ] Unit tests verify all 5 combat staged stats clamp at `Max Lv.5` with exact `3/5` per-level values (e.g., `Focus` Lv.1..5 = `0.06..0.30`; `MoveSpeed` Lv.1..5 = `0.036..0.18`; `EvadeDistance` / `EnergyGain` = `0.09..0.45`; `SkillHealBonus` = `0.12..0.60`), and `MythicDropDouble` clamps at `Max Lv.1`.
- [ ] Unit tests verify `Charm` never drops from `AccessoryDropRules.rollBossDrop` or `EquipmentDropRules.rollDrop`, always builds Legendary fixed affixes `{ EnclosureGoldRate +2, DummyMasteryRate +2, MythicDropDouble +1 }`, and loads from `AccessoryDataSheet.txt` with `isShopOnly = true` and `vfxEffectId`.
- [ ] Unit tests verify `applyMythicDoubleWeights`: e.g. `{ 1:50, 2:30, 3:14, 4:5, 5:1 }` -> `{ 1:49, 2:30, 3:14, 4:5, 5:2 }`; and edge case `{ 1:2, 5:10 }` clamps Common to `0` (`{ 1:0, 5:12 }`) with total weight preserved and no negative weights.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + Excel/Localization checks + all `lune` unit & sim tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/`, `Shared/Config/`, or `Server/Domain/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-102.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (do not edit client HUD files or Excel sheets).
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 7. Implementation Result
- **Date**: 2026-12-17
- **Model**: Grok 4.7 High
- **verify.ps1**: `PASS 624/624 (75 files)`
- Pure rules now use the v2 12-stat matrix, `0/0/1/2/3` random affixes, Charm fixed `{EnclosureGoldRate +2, DummyMasteryRate +2, MythicDropDouble +1}`, and `applyMythicDoubleWeights`. Shop-only charms `3007`/`3008` load with `sourceBossId = 0` and `dropWeight = 0` and are excluded from boss and field drop rolls.
- `EquipmentSessionDomain` passes `mythicDoubleActive` into weapon/armor crafts and `grantBossAccessoryDrop`. `CombatSessionDomain` does not roll gear, so it was left unchanged. `EquipmentRuntimeAdapter.rollGear` still omits the flag; live field/boss Diablo drops will not double Mythic weight until that adapter is wired.
