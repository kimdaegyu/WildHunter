# TASK-105: Clean Gear Tables (`WeaponItemDataSheet`, `BaseMaxHP`, `BaseAttackPower`), Starter Greatsword & 33-Sprite Atlas Binding

- **Owner**: Cursor (Implementation + Roblox Studio MCP Upload) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: HackAndSlash

## 1. Goal (1-2 sentences)
Migrate the equipment loader, drop/crafting pools, client equipment HUD, and new-account profile defaults to the cleaned v2 data sheets: separate individual weapons in `WeaponItemDataSheet.xlsx` (keeping `WeaponDataSheet.xlsx` strictly as the 4-class combat archetype table), use single-fixed-stat columns (`BaseAttackPower` on Weapons/Accessories, `BaseMaxHP` on Armor), automatically grant & equip Starter Novice Greatsword (`Id = 1000`) on account creation, and re-upload the updated 33-sprite `EquipIconsAtlas_1.png` via Studio MCP.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Config/EquipmentTableLoader.luau`
- `src/ReplicatedStorage/Shared/Rules/AccessoryDropRules.luau` *(use `baseAttackPower` fixed override instead of legacy `damageMin..criRateMax`)*
- `src/ReplicatedStorage/Shared/Rules/EquipmentDropRules.luau` *(filter out `canDrop == false` / `isStarter == true` weapons; forward accessory `baseAttackPower` fixed override)*
- `src/ReplicatedStorage/Shared/Rules/CraftingRules.luau` *(reject crafting when `recipe.canCraft == false` / `isStarter == true`)*
- `src/ServerScriptService/Server/Core/DataConfig.luau` *(grant & equip Starter Greatsword `Id = 1000` in `DataConfig.default` + safe bootstrap helper for empty legacy profiles)*
- `src/ServerScriptService/Server/Adapters/EquipmentRuntimeAdapter.luau` *(load `TableData.rows("WeaponItemDataSheet")` into `EquipmentTableLoader.build`; ensure starter weapon on empty profiles on load)*
- `src/StarterPlayer/StarterPlayerScripts/Client/EquipmentHudController.client.luau` *(load `TableData.rows("WeaponItemDataSheet")` into `EquipmentTableLoader.build`; hide `canCraft == false` items such as Starter `1000` from the Craft tab)*
- `src/ReplicatedStorage/Core/Atlases/EquipIconsPages.luau` *(re-upload updated 33-sprite `assets/atlases/EquipIcons/pages/EquipIconsAtlas_1.png` via Roblox Studio MCP and update `[1] = <NewAssetId>`)*
- Tests referencing real sheets / `DataConfig.default`:
  - `tests/unit/EquipmentTableLoader.spec.luau`
  - `tests/unit/AccessoryDropRules.spec.luau`
  - `tests/unit/EquipmentDropRules.spec.luau`
  - `tests/unit/CraftingRules.spec.luau`
  - `tests/unit/DataConfig.spec.luau`
  - `tests/unit/EquipmentSessionDomain.spec.luau`
  - `tests/sim/EquipmentBuilds.spec.luau`
  - `tests/sim/DiabloFarmingBalance.spec.luau`
  - `tests/sim/Zone1EconomyBalance.spec.luau`
  - `tests/unit/Zone1LayoutAndPreview.spec.luau`

### Out of Scope (Do NOT touch)
- `WeaponDataSheet.xlsx` & `CombatTableLoader.luau` — `WeaponDataSheet` stays the 4-class combat archetype table (`GaugeMax`, `FullChargeBuff*`, moveset keys).
- Excel `.xlsx` / `.txt` files, `WildHunter.csv`, `atlas-config.json`, and `assets/atlases/EquipIcons/*` — already updated and synced by Antigravity.
- Combat action FSM, boss combat, or Pen idle systems.

## 3. Reference (Optional — KDS Reuse)
- Updated sheets & schema SSOT: `docs/DATA_SCHEMA.md` (§3, §3.1, §6, §8), `docs/Equipment_Slot_Stat_Matrix.xlsx`, `src/ReplicatedStorage/Shared/Table/WeaponItemDataSheet.txt`, `ArmorPartDataSheet.txt`, `AccessoryDataSheet.txt`.

## 4. Specification & Data Contracts

### 4.1 `EquipmentTableLoader.luau` — Cleaned v2 Sheet Parsing
- **`WeaponCatalogEntry` (loaded from `WeaponItemDataSheet.txt`)**:
  - Read `BaseAttackPower` (fallback to legacy `BaseDamage` only if `BaseAttackPower` is missing so synthetic unit tests don't break unnecessarily).
  - Read optional `BaseCriRate` (default `0`), `GaugeMax` (default `100`) — no longer required columns in `WeaponItemDataSheet`.
  - Read boolean flags:
    - `isStarter: boolean` (`IsStarter == "TRUE"`, default `false`)
    - `canDrop: boolean` (`CanDrop ~= "FALSE"` and not `isStarter`, default `true`)
    - `canCraft: boolean` (`CanCraft ~= "FALSE"` and not `isStarter`, default `true`)
  - When `isStarter == true` or `canCraft == false`: allow `CraftMats == ""` and `CraftGold == 0`.
  - Fixed override on recipe/drop template: `fixedBaseOverrides = if baseAttackPower > 0 then { AttackPower = normalizedBase(baseAttackPower, tier) } else nil`.
  - Populate `weaponDropTemplates` / `weaponList` cleanly; `weaponList` includes Starter `1000` (so `weaponsById[1000]` resolves name, icon, tier, `modelAssetId`, `weaponType`), while `recipe.canCraft = canCraft` and `canDrop = canDrop` flag eligibility.
- **`ArmorCatalogEntry` (loaded from `ArmorPartDataSheet.txt`)**:
  - Read `BaseMaxHP` (fallback to legacy `BonusHP` if absent).
  - Make legacy `BonusDefense`, `BonusDamage`, `BonusCriRate` optional with default `0` (they are removed from `ArmorPartDataSheet.xlsx`).
  - `fixedBaseOverrides = if baseMaxHP > 0 then { MaxHP = normalizedBase(baseMaxHP, tier) } else nil` (ONLY `MaxHP` — zero Defense/Damage fixed overrides!).
- **`AccessoryCatalogEntry` (loaded from `AccessoryDataSheet.txt`)**:
  - Read `BaseAttackPower` (fallback `0` if absent, or legacy `DamageMin` if `BaseAttackPower` absent).
  - Make legacy `DamageMin`, `DamageMax`, `HPMin`, `HPMax`, `CriRateMin`, `CriRateMax` optional with default `0` (removed from `AccessoryDataSheet.xlsx`).
  - Keep `isShopOnly: boolean` and `vfxEffectId: string`.
  - Store `baseAttackPower: number` and `fixedBaseOverrides = if slot ~= "Charm" and baseAttackPower > 0 then { AttackPower = normalizedBase(baseAttackPower, tier) } else nil` on `AccessoryTemplate` / `AccessoryDropTemplate`.

### 4.2 Fixed-Stat Override Propagation in Drops & Crafting
- **`AccessoryDropRules.rollBossDrop`** & **`EquipmentDropRules.rollDrop`**:
  - Forward `fixedBaseOverrides = template.fixedBaseOverrides` (from `BaseAttackPower`) into `EquipmentAffixRules.rollAffixes(...)` for droppable accessories (`Necklace`, `Earring`, `Ring`), so each accessory template's `BaseAttackPower` directly drives its fixed `AttackPower` scaled by `Grade.EquipStatMult`!
  - In `EquipmentDropRules.rollDrop`: skip any weapon template where `template.canDrop == false` or `template.isStarter == true` (so Starter Greatsword `1000` NEVER drops in field or boss encounters).
- **`CraftingRules.craftWeapon`**:
  - Reject with `(false, "NotCraftable")` if `recipe.canCraft == false` (so Starter Greatsword `1000` cannot be crafted at the Forge).

### 4.3 Starter Novice Greatsword (`Id = 1000`) on Account Creation (`DataConfig.luau`)
- Export constant & pure builder in `DataConfig.luau`:
  ```luau
  DataConfig.STARTER_WEAPON_UID = "starter_weapon_1000"
  DataConfig.STARTER_WEAPON_TEMPLATE_ID = 1000
  DataConfig.STARTER_WEAPON_BASE_ATK = 18

  function DataConfig.createStarterWeapon(): ProfileWeapon
  -- Returns fresh table:
  -- {
  --   uid = "starter_weapon_1000",
  --   templateId = 1000,
  --   weaponType = "Greatsword",
  --   gradeId = 1,
  --   affixes = { { statKey = "AttackPower", value = 18, isFixed = true } },
  --   locked = false,
  -- }
  ```
- Update `DataConfig.default`:
  - `weapons = { DataConfig.createStarterWeapon() }`
  - `equippedWeaponUid = DataConfig.STARTER_WEAPON_UID`
- Add pure helper `DataConfig.ensureStarterWeapon(profile: PlayerProfile): PlayerProfile`:
  - If `#profile.weapons == 0` and `profile.equippedWeaponUid == nil`: returns a shallow-cloned profile with `weapons = { DataConfig.createStarterWeapon() }` and `equippedWeaponUid = DataConfig.STARTER_WEAPON_UID`.
  - Otherwise returns `profile` unchanged (never duplicates starter weapon if the player already owns any weapon).
  - Call `ensureStarterWeapon` on player profile load inside `EquipmentRuntimeAdapter.luau` so even existing empty studio saves receive the starter greatsword safely without breaking `schemaVersion = 5`.
- **Edge Case Guard**: Because `equippedWeaponUid == "starter_weapon_1000"`, existing `DismantleRules` automatically protects the starter weapon from being dismantled while equipped; if the player equips a better weapon later, they may freely dismantle or keep the starter weapon.

### 4.4 Client & Runtime Wiring + Studio MCP Atlas Upload
1. Update `EquipmentRuntimeAdapter.luau` and `EquipmentHudController.client.luau` to pass `weapons = TableData.rows("WeaponItemDataSheet")` to `EquipmentTableLoader.build(...)`.
2. In `EquipmentHudController.client.luau` Craft tab: skip weapon entries where `weapon.recipe.canCraft == false` (hide Starter `1000` from Craft list, while keeping it fully visible in Equipment & Bag with icon `1000`!).
3. Upload the updated 33-sprite `assets/atlases/EquipIcons/pages/EquipIconsAtlas_1.png` (now containing `1000` + `1101..1104` in addition to the previous 28 sprites) via Roblox Studio MCP (`upload_image`) and update `[1] = <NewAssetId>` in `src/ReplicatedStorage/Core/Atlases/EquipIconsPages.luau`.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `EquipmentTableLoader.build` loads all 9 weapons from `WeaponItemDataSheet.txt` (`1000`, `1001..1004`, `1101..1104`), all 16 armors from `ArmorPartDataSheet.txt` (`BaseMaxHP` only), and all 8 accessories from `AccessoryDataSheet.txt` (`BaseAttackPower` + `IsShopOnly` + `VfxEffectId`).
- [x] Starter Greatsword (`1000`) is present in `DataConfig.default.weapons`, equipped in `DataConfig.default.equippedWeaponUid`, passes `DataConfig.check(DataConfig.default)`, NEVER drops in `EquipmentDropRules.rollDrop`, and returns `"NotCraftable"` in `CraftingRules.craftWeapon`.
- [x] `DataConfig.ensureStarterWeapon` grants and equips `1000` for empty profiles and is a no-op when the player already owns weapons.
- [x] Droppable accessories use `BaseAttackPower` as their fixed `AttackPower` scaled by grade (`1.0x..4.5x`).
- [x] `EquipIconsPages.luau` updated with the new 33-sprite atlas AssetId.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + Excel/Localization checks + all `lune` unit & sim tests).

## 7. Completion Note
- **Date**: `2026-12-17`
- **Model**: `Grok 4.7 High`
- **AssetId**: `135519797364552` (`EquipIconsPages[1]`, 33-sprite `EquipIconsAtlas_1.png`)
- **verify.ps1**: `PASS 634/634 (75 files)`
- Loader reads `WeaponItemDataSheet` (`BaseAttackPower`, starter/drop/craft flags). Armor fixed override is `MaxHP` from `BaseMaxHP` only. Accessories forward `BaseAttackPower`. New and empty profiles get equipped starter greatsword `1000`. Craft tab hides `canCraft == false`. `WeaponDataSheet.xlsx`, `CombatTableLoader.luau`, and Excel sheets were not edited.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-105.md and implement strictly within its Scope & Files and Data Contracts.
Upload the updated 33-sprite `assets/atlases/EquipIcons/pages/EquipIconsAtlas_1.png` via Roblox Studio MCP and update `src/ReplicatedStorage/Core/Atlases/EquipIconsPages.luau`, then implement the `WeaponItemDataSheet` loader migration, cleaned `BaseMaxHP`/`BaseAttackPower` parsing, Starter Greatsword (`1000`) default profile + empty-profile guard, and updated tests.
Do NOT modify anything listed under Out of Scope (do not edit WeaponDataSheet.xlsx, CombatTableLoader.luau, or Excel sheets).
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files, uploaded AssetId, and test summary concisely.
```
