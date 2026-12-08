# TASK-012: M5-E1 Pure Equipment, Crafting, Boss Accessory & SkillTree Domain + DataConfig Schema v2

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Status**: DONE
- **Pillar**: Idle / HackAndSlash / BossAction (Milestone M5-E1 — Persistent Materials, Crafting, 8-Part Armor, 5-Slot Boss Accessories & SkillTree Pure Domain)

## 1. Goal (1-2 sentences)
Upgrade `DataConfig` (`schemaVersion = 1 -> 2` with a `DocumentService` migration and JSON-safe string-keyed maps) and build the 100% pure Luau `EquipmentTableLoader` + `EquipmentSessionDomain` wrapping existing M3 rules (`CraftingRules`, `EquipmentStatsRules`, `AccessoryDropRules`, `SkillTreeRules`, `HunterLevelRules`) so materials, crafted 5-Grade weapons/8-part armor, boss accessories, skill-tree ranks, and total combat stats are fully verified in Lune before wiring server/client adapters and Style 1 UI (`TASK-013`).

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Config/EquipmentTableLoader.luau` (100% pure Luau `--!strict` loader over `WeaponDataSheet`, `ArmorPartDataSheet`, `ArmorSetDataSheet`, `AccessoryDataSheet`, `SkillTreeDataSheet`, `GradeDataSheet`, `HunterLevelDataSheet`, `ItemDataSheet`)
- `src/ServerScriptService/Server/Domain/EquipmentSessionDomain.luau` (100% pure Luau `--!strict` orchestration for material storage, hunter EXP + skill points, weapon/armor crafting, boss accessory drops, 8-part armor & 5-slot accessory equipping, skill-tree upgrades, unified combat stat resolution, and UI snapshots)
- `tests/unit/EquipmentTableLoader.spec.luau`
- `tests/unit/EquipmentSessionDomain.spec.luau`

### Modify
- `src/ServerScriptService/Server/Core/DataConfig.luau` — bump `schemaVersion` from `1` to `2`, add JSON-safe persistent fields (`skillPoints`, `materials`, `skillRanks`, `weapons`, `armors`, `accessories`, `equippedWeaponUid`, `equippedArmor`, `equippedAccessories`), validate them in `DataConfig.check`, and add `DataConfig.migrations[1]` (`v1 -> v2`) matching `DocumentService` `Migrations` format.
- `src/ServerScriptService/Server/Domain/IdleSessionDomain.luau` — update `IdleSessionDomain.cloneProfile` so every v2 field is deep-copied cleanly without losing equipment/materials/skills during idle ticks (preserving backward compatibility with all existing tests).

### Out of Scope (Do NOT touch)
- Server/Client runtime adapters (`IdleLoopAdapter`, `CombatRuntimeAdapter`, `DungeonRuntimeAdapter`, `EquipmentRuntimeAdapter`) and Style 1 Equipment/Crafting/SkillTree modal UI (`TASK-013` / M5-E2 will wire them).
- `.xlsx` data sheets, `src/localization/WildHunter.csv`, or existing M1–M4 pure rule modules (`CraftingRules`, `EquipmentStatsRules`, `AccessoryDropRules`, `SkillTreeRules`, `HunterLevelRules`, `BigNumberRules`, `WeightedRollRules`).

## 3. Mandatory Harness Rules
- **Pure Logic Boundary**: `EquipmentTableLoader.luau`, `EquipmentSessionDomain.luau`, `DataConfig.luau`, and `IdleSessionDomain.luau` MUST remain 100% pure Luau with `--!strict` (ZERO `game`, `workspace`, `Players`, `RunService`, `Instance`, `task`, `HttpService`).
- **Dual Require Pattern**: Use the established `if script then ... else loadModule(...)` pattern inside `EquipmentTableLoader.luau` and `EquipmentSessionDomain.luau` so both Lune and Roblox resolve modules identically.
- **Roblox DataStore JSON Safety**: Sparse numeric-keyed tables break Roblox DataStore JSON encoding. Every dictionary map persisted inside `DataConfig.PlayerProfile` (`materials`, `skillRanks`, `equippedArmor`, `equippedAccessories`) MUST use **string keys** (e.g. `materials["101"] = 5`, `skillRanks["1"] = 2`, `equippedArmor["Head"] = "armor-1"`).
- **Immutability**: Every `EquipmentSessionDomain` function MUST return a new `PlayerProfile` without mutating the caller's tables.

## 4. Specification & Data Contracts

### 4.1 `src/ServerScriptService/Server/Core/DataConfig.luau` (Schema v2 + Migration)
Add types (re-using exact field shapes from `CraftingRules` & `AccessoryDropRules` without adding Roblox dependencies):
```luau
export type ProfileWeapon = {
	uid: string,
	templateId: number,
	weaponType: "Greatsword" | "Hammer" | "DualBlades" | "Staff",
	gradeId: number,
}

export type ProfileArmor = {
	uid: string,
	templateId: number,
	slot: "Head" | "Torso" | "Shoulder" | "Hands" | "UpperArm" | "LowerArm" | "Legs" | "Feet",
	setId: number,
	gradeId: number,
}

export type ProfileAccessory = {
	uid: string,
	templateId: number,
	slot: "Ring" | "Earring" | "Necklace",
	gradeId: number,
	damage: number,
	hp: number,
	criRate: number,
}
```
Extend `PlayerProfile` (keeping all existing v1 fields intact):
- `schemaVersion: number` (`default = 2`)
- `skillPoints: number` (`default = 0`, non-negative int)
- `materials: { [string]: number }` (`default = {}`, keys are canonical positive integer strings `"1"`, `"101"`, etc.; values are positive ints `>= 1`; `0` entries are removed)
- `skillRanks: { [string]: number }` (`default = {}`, keys are canonical positive integer strings; values are positive ints `>= 1`)
- `weapons: { ProfileWeapon }` (`default = {}`)
- `armors: { ProfileArmor }` (`default = {}`)
- `accessories: { ProfileAccessory }` (`default = {}`)
- `equippedWeaponUid: string?` (`default = nil`)
- `equippedArmor: { [string]: string }` (`default = {}`, keys must be valid 8 armor slots; values non-empty strings)
- `equippedAccessories: { [string]: string }` (`default = {}`, keys must be valid 5 accessory equip slots `"RingL" | "RingR" | "EarringL" | "EarringR" | "Necklace"`; values non-empty strings)

`DataConfig.check(value)` MUST validate:
- All v1 fields AND all v2 fields above (rejecting non-string keys in maps, negative/NaN/Inf/fractional counts, invalid gradeIds outside `1..5`, invalid weaponType / armor slot / accessory slot, `criRate` outside `[0, 1]`, or non-array equipment lists).

`DataConfig.migrations`:
- Follow `DocumentService/Types.luau` (`{ { backwardsCompatible: boolean, migrate: (data: any) -> any } }`):
  - `migrations[1]`: `{ backwardsCompatible = false, migrate = function(data: any): any ... end }`.
  - Given a v1 profile table (missing v2 fields, `schemaVersion == 1`), returns a cloned table preserving all existing v1 data, setting `schemaVersion = 2`, and initializing any missing v2 fields to their empty/zero defaults (`skillPoints = 0`, `materials = {}`, `skillRanks = {}`, `weapons = {}`, `armors = {}`, `accessories = {}`, `equippedWeaponUid = nil`, `equippedArmor = {}`, `equippedAccessories = {}`).
  - Must also be idempotent if called on an already-v2 profile (preserves existing v2 contents).

### 4.2 `src/ReplicatedStorage/Shared/Config/EquipmentTableLoader.luau` (100% Pure Luau)
```luau
export type EquipmentTablesInput = {
	weapons: { { [string]: string } },
	armorParts: { { [string]: string } },
	armorSets: { { [string]: string } },
	accessories: { { [string]: string } },
	skillTree: { { [string]: string } },
	grades: { { [string]: string } },
	hunterLevels: { { [string]: string } },
	items: { { [string]: string } },
}

export type WeaponCatalogEntry = {
	id: number,
	weaponType: CraftingRules.WeaponType,
	nameKey: string,
	tier: number,
	baseDamage: number,
	baseCriRate: number,
	gaugeMax: number,
	modelAssetId: string,
	recipe: CraftingRules.WeaponRecipe,
}

export type ArmorCatalogEntry = {
	id: number,
	slot: CraftingRules.ArmorSlot,
	setId: number,
	nameKey: string,
	bonusHP: number,
	bonusDamage: number,
	bonusCriRate: number,
	recipe: CraftingRules.ArmorRecipe,
}

export type ArmorSetCatalogEntry = EquipmentStatsRules.ArmorSetConfig & {
	nameKey: string,
}

export type AccessoryCatalogEntry = AccessoryDropRules.AccessoryTemplate & {
	nameKey: string,
}

export type SkillNodeCatalogEntry = SkillTreeRules.SkillNodeConfig & {
	nameKey: string,
}

export type ItemCatalogEntry = {
	id: number,
	code: string,
	nameKey: string,
	category: string,
	gradeId: number,
}

export type LoadedEquipmentData = {
	weaponsById: { [number]: WeaponCatalogEntry },
	weaponList: { WeaponCatalogEntry }, -- sorted ascending by id
	weaponTemplatesById: { [number]: EquipmentStatsRules.WeaponTemplateStats },
	armorsById: { [number]: ArmorCatalogEntry },
	armorList: { ArmorCatalogEntry }, -- sorted ascending by id
	armorTemplatesById: { [number]: EquipmentStatsRules.ArmorTemplateStats },
	armorSetsById: { [number]: ArmorSetCatalogEntry },
	accessoriesById: { [number]: AccessoryCatalogEntry },
	accessoryTemplates: { AccessoryDropRules.AccessoryTemplate }, -- sorted ascending by id
	skillNodesById: { [number]: SkillNodeCatalogEntry },
	skillNodeList: { SkillNodeCatalogEntry }, -- sorted ascending by id
	gradeStatMultById: { [number]: number },
	defaultGradeWeights: { WeightedRollRules.WeightedEntry },
	hunterLevelsByLevel: { [number]: HunterLevelRules.HunterLevelConfig },
	itemsById: { [number]: ItemCatalogEntry },
}
```
Required function:
- `EquipmentTableLoader.build(tables: EquipmentTablesInput): LoadedEquipmentData`
  - Uses `CraftingRules.parseMaterialList` (wrapped safely via `pcall` so malformed rows are skipped cleanly instead of crashing) and `WeightedRollRules.parseWeightedList` (likewise skipping malformed rows).
  - Validates slot enums (`WeaponType`, `ArmorSlot`, `AccessoryTemplateSlot`, `SetBonusStat`, `SkillTreeRules.StatType`, `CostType`) and skips invalid rows cleanly.

### 4.3 `src/ServerScriptService/Server/Domain/EquipmentSessionDomain.luau` (100% Pure Luau)
```luau
export type MaterialDelta = {
	itemId: number,
	count: number,
}

export type ResolvedCombatProfile = {
	loadout: EquipmentStatsRules.Loadout,
	skillModifiers: SkillTreeRules.CombatModifiers,
	totalStats: EquipmentStatsRules.TotalStats,
}

export type EquipmentSnapshot = {
	hunterLevel: number,
	hunterExp: number,
	skillPoints: number,
	gold: number,
	materials: { [string]: number },
	skillRanks: { [string]: number },
	weapons: { DataConfig.ProfileWeapon },
	armors: { DataConfig.ProfileArmor },
	accessories: { DataConfig.ProfileAccessory },
	equippedWeaponUid: string?,
	equippedArmor: { [string]: string },
	equippedAccessories: { [string]: string },
	totalStats: EquipmentStatsRules.TotalStats,
	skillModifiers: SkillTreeRules.CombatModifiers,
}
```
Required pure functions (all immutable — never mutate `profile` or caller arguments):
1. `EquipmentSessionDomain.addMaterials(profile: DataConfig.PlayerProfile, drops: { MaterialDelta }): DataConfig.PlayerProfile`
   - Adds positive integer `count` for positive integer `itemId` into `nextProfile.materials[tostring(itemId)]` (clamped safely `<= 1e9`, ignoring non-finite or `<= 0` entries).
2. `EquipmentSessionDomain.grantHunterExp(profile: DataConfig.PlayerProfile, data: EquipmentTableLoader.LoadedEquipmentData, expAmount: number): (DataConfig.PlayerProfile, number, number)`
   - Delegates to `HunterLevelRules.addExp({ hunterLevel = profile.hunterLevel, hunterExp = profile.hunterExp, skillPoints = profile.skillPoints }, data.hunterLevelsByLevel, expAmount)`.
   - Returns `(nextProfile, levelsGained, skillPointsGained)` with updated `hunterLevel`, `hunterExp`, and `skillPoints`.
3. `EquipmentSessionDomain.craftWeapon(profile: DataConfig.PlayerProfile, data: EquipmentTableLoader.LoadedEquipmentData, weaponTemplateId: number, uid: string, rng: () -> number): (boolean, DataConfig.PlayerProfile | string, DataConfig.ProfileWeapon?)`
   - Rejects unknown `weaponTemplateId` (`"UnknownRecipe"`) or empty `uid` (`"InvalidUid"`).
   - Converts string-keyed `profile.materials` to numeric wallet for `CraftingRules.craftWeapon`, spends gold/materials (deleting zero-count material keys so `DataConfig.check` stays clean!), appends created weapon to `nextProfile.weapons`, and returns `(true, nextProfile, createdWeapon)`.
4. `EquipmentSessionDomain.craftArmor(profile: DataConfig.PlayerProfile, data: EquipmentTableLoader.LoadedEquipmentData, armorTemplateId: number, uid: string, rng: () -> number): (boolean, DataConfig.PlayerProfile | string, DataConfig.ProfileArmor?)`
   - Same pattern via `CraftingRules.craftArmor`, appending to `nextProfile.armors`.
5. `EquipmentSessionDomain.grantBossAccessoryDrop(profile: DataConfig.PlayerProfile, data: EquipmentTableLoader.LoadedEquipmentData, bossMonsterId: number, uid: string, rng: () -> number): (boolean, DataConfig.PlayerProfile | string, DataConfig.ProfileAccessory?)`
   - Rejects empty `uid` (`"InvalidUid"`).
   - Delegates to `AccessoryDropRules.rollBossDrop(bossMonsterId, data.accessoryTemplates, data.gradeStatMultById, uid, rng)`.
   - On success, appends rolled accessory to `nextProfile.accessories` and returns `(true, nextProfile, dropped)`.
6. `EquipmentSessionDomain.equipWeapon(profile: DataConfig.PlayerProfile, weaponUid: string?): (boolean, DataConfig.PlayerProfile | string)`
   - `weaponUid == nil`: unequips (`equippedWeaponUid = nil`).
   - Non-nil: verifies `weaponUid` exists in `profile.weapons` (else `"ItemNotOwned"`), sets `nextProfile.equippedWeaponUid = weaponUid`.
7. `EquipmentSessionDomain.equipArmor(profile: DataConfig.PlayerProfile, slot: CraftingRules.ArmorSlot, armorUid: string?): (boolean, DataConfig.PlayerProfile | string)`
   - Validates `EquipmentStatsRules.isValidArmorSlot(slot)` (else `"InvalidSlot"`).
   - `armorUid == nil`: removes `nextProfile.equippedArmor[slot] = nil`.
   - Non-nil: verifies ownership in `profile.armors` (else `"ItemNotOwned"`) and `piece.slot == slot` (else `"ArmorSlotMismatch"`), sets `nextProfile.equippedArmor[slot] = armorUid`.
8. `EquipmentSessionDomain.equipAccessory(profile: DataConfig.PlayerProfile, equipSlot: EquipmentStatsRules.AccessoryEquipSlot, accessoryUid: string?): (boolean, DataConfig.PlayerProfile | string)`
   - Validates `equipSlot` is one of `"RingL" | "RingR" | "EarringL" | "EarringR" | "Necklace"` (else `"InvalidSlot"`).
   - `accessoryUid == nil`: removes `nextProfile.equippedAccessories[equipSlot] = nil`.
   - Non-nil: verifies ownership in `profile.accessories` (else `"ItemNotOwned"`), verifies `EquipmentStatsRules.canEquipAccessoryInSlot(equipSlot, item)` (else `"AccessorySlotMismatch"`), and verifies `accessoryUid` is not already equipped in a *different* accessory slot (else `"DuplicateAccessoryUid"`). Sets `nextProfile.equippedAccessories[equipSlot] = accessoryUid`.
9. `EquipmentSessionDomain.upgradeSkillNode(profile: DataConfig.PlayerProfile, data: EquipmentTableLoader.LoadedEquipmentData, nodeId: number): (boolean, DataConfig.PlayerProfile | string)`
   - Converts string-keyed `profile.skillRanks` to numeric `SkillTreeRules.SkillTreeState`, calls `SkillTreeRules.upgrade(state, data.skillNodesById, nodeId)`, and writes updated `skillPoints`, `gold`, and string-keyed `skillRanks` back to `nextProfile`.
10. `EquipmentSessionDomain.resolveCombatStats(profile: DataConfig.PlayerProfile, data: EquipmentTableLoader.LoadedEquipmentData, activeWeaponType: CraftingRules.WeaponType, masteryDamagePctPerPoint: number): ResolvedCombatProfile`
    - Resolves `loadout` from `equippedWeaponUid`, `equippedArmor`, `equippedAccessories` (safely ignoring any dangling/stale UIDs).
    - Reads `hunterBaseDamage` & `hunterBaseHP` from `data.hunterLevelsByLevel[profile.hunterLevel]` (falling back to level 1).
    - Computes `skillModifiers = SkillTreeRules.computeModifiers(numericRanks, data.skillNodesById, activeWeaponType)`.
    - Computes `masteryDamageMult = 1 + (masteryPoints * pct / 100)` using `profile.weaponMastery[activeWeaponType]`.
    - Calls `EquipmentStatsRules.computeTotalStats(...)` with `skillDamageMult = skillModifiers.damageMult`, `skillCriRateAdd = skillModifiers.criRateAdd`, `masteryDamageMult = masteryDamageMult`.
11. `EquipmentSessionDomain.buildSnapshot(profile: DataConfig.PlayerProfile, data: EquipmentTableLoader.LoadedEquipmentData, activeWeaponType: CraftingRules.WeaponType, masteryDamagePctPerPoint: number): EquipmentSnapshot`
    - Builds a deep-copied snapshot including `totalStats` and `skillModifiers` ready for RemoteEvent serialization.

## 5. Edge Cases to Cover in Tests
1. `tests/unit/EquipmentTableLoader.spec.luau`:
   - Loads all 8 real `.txt` sheets: 4 weapons (`1001..1004`), 16 armor parts (`2001..2008` Bone Hunter + `2101..2108` Ash Wyvern), 2 armor sets (`1`, `2`), 6 AshWyvern accessories (`3001..3006`), 10 skill tree nodes (`1..10`), 5 grades (`1..5`), 15 hunter levels (`1..15`), and 5 items.
   - Skips malformed `CraftMats` / `GradeWeights` / unknown slots without throwing.
2. `tests/unit/EquipmentSessionDomain.spec.luau`:
   - **DataConfig v2 & Migration**:
     - `DataConfig.default` passes `DataConfig.check`.
     - `DataConfig.migrations[1].migrate(legacyV1Profile)` upgrades a v1 profile (with existing gold, penMonsters, weaponMastery) cleanly to `schemaVersion = 2` and passes `DataConfig.check`, and running it again on a v2 profile preserves existing materials/weapons/skillRanks.
     - `DataConfig.check` rejects non-string keys in `materials`, zero/negative material counts, invalid armor/accessory slots, and out-of-range gradeIds (`0`, `6`).
   - **IdleSessionDomain.cloneProfile**: Preserves all v2 equipment/materials/skill fields cleanly across idle `tick`/`hitDummy`.
   - **Materials & Hunter EXP**: `addMaterials` accumulates string-keyed counts and ignores `0`/negative/`NaN`; `grantHunterExp` awards both `hunterLevel` and `skillPoints` from `HunterLevelDataSheet`.
   - **Crafting & Boss Drops**: `craftWeapon` and `craftArmor` reject low Hunter Level / insufficient gold / insufficient mats without spending anything; successful craft deducts exact gold & materials (pruning `0` keys so `DataConfig.check` passes!) and rolls deterministic Grade 1–5 via injected `rng`. `grantBossAccessoryDrop` rolls valid `AshWyvern` (`bossMonsterId = 101`) accessories and returns `"NoBossDropPool"` for non-boss IDs.
   - **Equipping & Set Bonuses**: Equipping 4 Bone Hunter + 4 Ash Wyvern armor parts activates `4+4` set bonuses (`DamagePct`, `PartBreakPct`, `CriRateAdd`) in `resolveCombatStats`; rejects wrong armor slot (`"ArmorSlotMismatch"`), wrong accessory slot (`"AccessorySlotMismatch"`), duplicate accessory UID across `RingL` & `RingR` (`"DuplicateAccessoryUid"`), and unowned UIDs (`"ItemNotOwned"`).
   - **Skill Tree**: Upgrading prerequisite + dependent node spends `skillPoints`, updates string-keyed `skillRanks`, and reflects immediately in `resolveCombatStats` (`skillModifiers` + `totalStats`).
   - **Immutability**: Input `PlayerProfile` tables are never mutated by any operation.

## 6. Acceptance Criteria (Automated Tests Only)
- [ ] `EquipmentTableLoader.luau`, `EquipmentSessionDomain.luau`, `DataConfig.luau`, and `IdleSessionDomain.luau` are 100% pure Luau with `--!strict` (zero Roblox globals).
- [ ] Every mutated profile returned by `EquipmentSessionDomain` passes `DataConfig.check(profile) == true`.
- [ ] `tests/unit/EquipmentTableLoader.spec.luau` and `tests/unit/EquipmentSessionDomain.spec.luau` cover every happy path and edge case above.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
