# TASK-003: M3 Equipment, 5-Grade Crafting, Boss Accessory Drops & Hunter Level Core

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Status**: DONE
- **Pillar**: Progression / Equipment (Milestone M3)

## 1. Goal
Implement the 100% pure-Luau equipment & progression core rules for WildHunter:
1. Hunter Level EXP progression, multi-level-up skill point rewards, and dungeon/crafting unlock checks.
2. Material-based Weapon & 8-Part Armor crafting with **5-Grade random roll (`GradeId 1..5`)** on craft.
3. Boss-kill random **5-Slot Accessory** drops (`RingL`/`RingR`, `EarringL`/`EarringR`, `Necklace`) with Grade roll + stat rolls scaled by `Grade.EquipStatMult`.
4. Equipment loadout validation and unified stat resolver combining Hunter base stats + Weapon + 8-Part Armor + **2-Set & 4-Set Bonuses** (`4+4` / `4+2+2` hybrids) + 5-Slot Accessories + Weapon Mastery + Skill Tree modifiers.

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Rules/HunterLevelRules.luau`
- `src/ReplicatedStorage/Shared/Rules/CraftingRules.luau`
- `src/ReplicatedStorage/Shared/Rules/AccessoryDropRules.luau`
- `src/ReplicatedStorage/Shared/Rules/EquipmentStatsRules.luau`
- `tests/unit/HunterLevelRules.spec.luau`
- `tests/unit/CraftingRules.spec.luau`
- `tests/unit/AccessoryDropRules.spec.luau`
- `tests/unit/EquipmentStatsRules.spec.luau`
- `tests/sim/EquipmentBuilds.spec.luau`

### Out of Scope (Do NOT touch)
- Roblox Adapters, RemoteEvents, UI, Inventory persistence migration in `DataConfig.luau` (kept clean until M4/M5 persistence wiring), Combat FSM (`TASK-002`), Pen Idle (`TASK-001`), Dungeons/Boss FSM (M4).
- Do NOT edit `.xlsx` files or `scripts/sync_*.py`.

## 3. Reference & Sibling Require Rule
- **Roblox + Lune Dual Sibling Import Rule** (MANDATORY for any rule importing sibling rules):
  ```luau
  local loadModule = require :: any
  local BigNumberRules = if script then require((script.Parent :: any).BigNumberRules) else loadModule("./BigNumberRules")
  local WeightedRollRules = if script then require((script.Parent :: any).WeightedRollRules) else loadModule("./WeightedRollRules")
  ```
- Seeded M3 serialized tables under `src/ReplicatedStorage/Shared/Table/`:
  - `GradeDataSheet.txt` (Grades `1..5`, `EquipStatMult`: `1.0`, `1.35`, `1.85`, `2.75`, `4.5`)
  - `ItemDataSheet.txt` (`1`, `2`, `101`, `102`, `105`)
  - `HunterLevelDataSheet.txt` (Levels `1..15`)
  - `WeaponDataSheet.txt` (`1001..1004`, with `CraftGradeWeights` & `CraftMats`)
  - `ArmorSetDataSheet.txt` (Sets `1=BoneHunter`, `2=AshWyvern`)
  - `ArmorPartDataSheet.txt` (16 parts: 8 slots × 2 sets, `2001..2008`, `2101..2108`)
  - `AccessoryDataSheet.txt` (6 templates dropped by Boss `101`: `3001..3006`)
  - `MonsterDataSheet.txt` (with `MatDrops`)
- CSV loader for `tests/sim/`: `src/ReplicatedStorage/Core/CsvParser.luau`.

## 4. Specification & Data Contracts

### 4.1 `HunterLevelRules.luau`
```luau
export type HunterLevelConfig = {
	level: number,
	requiredExp: number,
	baseHP: number,
	baseDamage: number,
	skillPointsReward: number,
}

export type HunterProgressState = {
	hunterLevel: number,
	hunterExp: number,
	skillPoints: number,
}

export type ExpGainResult = {
	state: HunterProgressState,
	levelsGained: number,
	skillPointsGained: number,
}
```
Required pure functions (return new state without mutating caller):
1. `HunterLevelRules.addExp(state, levelsById: { [number]: HunterLevelConfig }, gainedExp: number): ExpGainResult`
   - Ignore non-finite / `<= 0` `gainedExp`.
   - Loop while next level (`level + 1`) exists in `levelsById` and `exp >= currentLevelCfg.requiredExp`: subtract `requiredExp`, increment `hunterLevel`, add `nextLevelCfg.skillPointsReward` to `skillPoints`.
   - At max level, keep remaining `hunterExp` non-negative (or cap at 0 if no next level exists; document consistently and test).
2. `HunterLevelRules.getBaseStats(hunterLevel: number, levelsById: { [number]: HunterLevelConfig }): (number, number)` -> returns `(baseHP, baseDamage)` (fallback to level 1 if missing).
3. `HunterLevelRules.isUnlocked(hunterLevel: number, requiredLevel: number): boolean` -> `hunterLevel >= math.max(1, requiredLevel)`.

### 4.2 `CraftingRules.luau`
```luau
export type WeaponType = "Greatsword" | "Hammer" | "DualBlades" | "Staff"
export type ArmorSlot = "Head" | "Torso" | "Shoulder" | "Hands" | "UpperArm" | "LowerArm" | "Legs" | "Feet"

export type MaterialCost = {
	itemId: number,
	count: number,
}

export type CraftWalletState = {
	hunterLevel: number,
	gold: number,
	materials: { [number]: number }, -- itemId -> count
}

export type WeaponRecipe = {
	id: number,
	weaponType: WeaponType,
	craftHunterLv: number,
	craftGold: number,
	craftMats: { MaterialCost },
	craftGradeWeights: { WeightedRollRules.WeightedEntry },
}

export type ArmorRecipe = {
	id: number,
	slot: ArmorSlot,
	setId: number,
	unlockHunterLv: number,
	craftGold: number,
	craftMats: { MaterialCost },
	craftGradeWeights: { WeightedRollRules.WeightedEntry },
}

export type WeaponInstance = {
	uid: string,
	templateId: number,
	weaponType: WeaponType,
	gradeId: number, -- 1..5
}

export type ArmorInstance = {
	uid: string,
	templateId: number,
	slot: ArmorSlot,
	setId: number,
	gradeId: number, -- 1..5
}
```
Required pure functions (immutable):
1. `CraftingRules.parseMaterialList(raw: string): { MaterialCost }`
   - Parses `"101:6;102:3;105:1"` into `{ MaterialCost }`. Empty/whitespace string returns `{}`. Throws on invalid/non-positive itemId or count.
2. `CraftingRules.canCraft(wallet: CraftWalletState, requiredHunterLv: number, craftGold: number, craftMats: { MaterialCost }): (boolean, string?)`
   - Checks in order: `"HunterLevelTooLow"`, `"InsufficientGold"`, `"InsufficientMaterials"`.
3. `CraftingRules.craftWeapon(wallet, recipe, defaultGradeWeights, uid, rng): (boolean, CraftWalletState | string, WeaponInstance?)`
   - Deducts gold via `BigNumberRules.sub` and subtracts all `craftMats`.
   - Rolls `gradeId` using `recipe.craftGradeWeights` if non-empty, else `defaultGradeWeights`.
   - Does NOT consume `rng()` if `canCraft` fails.
4. `CraftingRules.craftArmor(wallet, recipe, defaultGradeWeights, uid, rng): (boolean, CraftWalletState | string, ArmorInstance?)`
   - Same rules as `craftWeapon`, returning `ArmorInstance`.

### 4.3 `AccessoryDropRules.luau`
```luau
export type AccessoryTemplateSlot = "Ring" | "Earring" | "Necklace"

export type AccessoryTemplate = {
	id: number,
	slot: AccessoryTemplateSlot,
	sourceBossId: number,
	dropWeight: number,
	gradeWeights: { WeightedRollRules.WeightedEntry },
	damageMin: number,
	damageMax: number,
	hpMin: number,
	hpMax: number,
	criRateMin: number,
	criRateMax: number,
}

export type AccessoryInstance = {
	uid: string,
	templateId: number,
	slot: AccessoryTemplateSlot,
	gradeId: number, -- 1..5
	damage: number,
	hp: number,
	criRate: number,
}
```
Required pure function:
- `AccessoryDropRules.rollBossDrop(bossId: number, templates: { AccessoryTemplate }, gradeStatMultById: { [number]: number }, uid: string, rng: () -> number): (boolean, AccessoryInstance | string)`
  - Filters templates where `template.sourceBossId == bossId` and `template.dropWeight > 0`. Reject `"NoBossDropPool"` if empty.
  - Rolls one template using `WeightedRollRules.roll` on `dropWeight`.
  - Rolls `gradeId` (`1..5`) using `template.gradeWeights`.
  - Rolls base `damage`, `hp`, `criRate` linearly within `[min, max]` via `rng()`, then scales `damage` & `hp` (`math.floor(base * mult + 0.5)`) and `criRate` (`base * mult`, clamped `<= 1.0`) by `gradeStatMultById[gradeId] or 1.0`.

### 4.4 `EquipmentStatsRules.luau`
```luau
export type ArmorSlot = CraftingRules.ArmorSlot
export type AccessoryEquipSlot = "RingL" | "RingR" | "EarringL" | "EarringR" | "Necklace"

export type Loadout = {
	weapon: CraftingRules.WeaponInstance?,
	armor: { [ArmorSlot]: CraftingRules.ArmorInstance? },
	accessories: { [AccessoryEquipSlot]: AccessoryDropRules.AccessoryInstance? },
}

export type SetBonusStat = "DamagePct" | "HPPct" | "CriRateAdd" | "PartBreakPct" | "StunPct" | "DodgeCooldownReducePct" | "CritDamageAdd"

export type ArmorSetConfig = {
	id: number,
	set2Stat: SetBonusStat,
	set2Value: number,
	set4Stat: SetBonusStat,
	set4Value: number,
}

export type TotalStats = {
	damage: number,
	hp: number,
	criRate: number, -- clamped [0, 1]
	partBreakMult: number,
	stunMult: number,
	critDamageAdd: number,
	dodgeCooldownReduceAdd: number,
	activeSets: { [number]: number }, -- setId -> equipped piece count
}
```
Required pure functions:
1. `EquipmentStatsRules.isValidArmorSlot(slot: string): boolean` (exactly the 8 slots).
2. `EquipmentStatsRules.canEquipAccessoryInSlot(equipSlot: AccessoryEquipSlot, item: AccessoryDropRules.AccessoryInstance): boolean`
   - `RingL`/`RingR` -> `"Ring"`; `EarringL`/`EarringR` -> `"Earring"`; `Necklace` -> `"Necklace"`.
3. `EquipmentStatsRules.validateLoadout(loadout: Loadout): (boolean, string?)`
   - Rejects unknown armor slot or `armor[slot].slot ~= slot` (`"ArmorSlotMismatch"`).
   - Rejects invalid accessory slot or incompatible template slot (`"AccessorySlotMismatch"`).
   - Rejects duplicate `uid` equipped in two accessory slots (e.g. same Ring in `RingL` and `RingR` -> `"DuplicateAccessoryUid"`).
4. `EquipmentStatsRules.resolveSetCounts(armor: { [ArmorSlot]: CraftingRules.ArmorInstance? }): { [number]: number }`
5. `EquipmentStatsRules.computeTotalStats(input): TotalStats`
   - Combines:
     - Flat `Damage`: `hunterBaseDamage + weapon.baseDamage * weaponGradeMult + sum(armor.bonusDamage * armorGradeMult) + sum(acc.damage)`
     - Flat `HP`: `hunterBaseHP + sum(armor.bonusHP * armorGradeMult) + sum(acc.hp)`
     - `CriRate`: `weapon.baseCriRate + sum(armor.bonusCriRate * armorGradeMult) + sum(acc.criRate) + setBonusCriRate + skillCriRateAdd`, clamped `[0, 1]`.
     - Multipliers on `Damage`: `(1 + setDamagePct) * skillDamageMult * masteryDamageMult` via `BigNumberRules.mul` (safe up to `1e250`!).
     - Multipliers on `HP`: `math.floor(flatHP * (1 + setHPPct) + 0.5)`.
     - Also returns `partBreakMult = 1 + setPartBreakPct`, `stunMult = 1 + setStunPct`, `critDamageAdd`, `dodgeCooldownReduceAdd`, `activeSets`.

## 5. Edge Cases to Cover in Tests
1. `HunterLevelRules`: Single level-up, multi-level jump in one EXP drop (e.g. Lv 1 -> Lv 4 with exact cumulative skill points), negative/NaN EXP ignored, max level boundary.
2. `CraftingRules`: Hunter level too low, insufficient gold, missing one material in multi-material list (wallet & RNG untouched on failure!), successful Mythic (`Grade 5`) craft vs Common (`Grade 1`) craft, fallback to `defaultGradeWeights`.
3. `AccessoryDropRules`: Boss with no drop pool returns `"NoBossDropPool"`, deterministic rolls hit min/max bounds and scale cleanly by `Grade 5 = 4.5x`.
4. `EquipmentStatsRules`:
   - All 8 armor slots validated; mismatched armor slot rejected.
   - `Ring` allowed in `RingL`/`RingR` but rejected in `Necklace`; duplicate ring `uid` in `RingL` + `RingR` rejected.
   - **Hybrid `4+4` set build** (4 BoneHunter + 4 AshWyvern across 8 armor parts) activates BOTH sets' 2-piece AND 4-piece bonuses simultaneously!
   - Large weapon mastery multiplier (`1e100`) remains finite via `BigNumberRules`.
5. `tests/sim/EquipmentBuilds.spec.luau`:
   - Loads real M3 `.txt` tables (`GradeDataSheet`, `ItemDataSheet`, `HunterLevelDataSheet`, `WeaponDataSheet`, `ArmorSetDataSheet`, `ArmorPartDataSheet`, `AccessoryDataSheet`, `MonsterDataSheet`) via `CsvParser`.
   - Verifies referential integrity (every `CraftMats` itemId exists in `ItemDataSheet`, every `ArmorPart.SetId` exists in `ArmorSetDataSheet`, every `Accessory.SourceBossId` exists as an `IsBoss=TRUE` monster in `MonsterDataSheet`, all 8 armor slots present for each set).
   - Simulates progression from Starter Common build -> Crafted Epic `4+4` Hybrid Set + Mythic Weapon + 5 Boss Accessories and asserts strictly increasing Damage, HP, and CriRate.

## 6. Acceptance Criteria (Automated Tests Only)
- [ ] All 4 pure rule modules implemented with `--!strict`, Roblox+Lune dual sibling require, and zero Roblox engine globals.
- [ ] Unit specs (4 files) + `tests/sim/EquipmentBuilds.spec.luau` pass deterministically.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
