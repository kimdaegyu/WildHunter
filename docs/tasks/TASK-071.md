# TASK-071: Diablo Field/Boss 14-Slot Equipment Drops, Magic Find & Inventory Cap

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: HackAndSlash / BossAction

## 1. Goal (1-2 sentences)
Implement Diablo-style repeated farming loot drops (`EquipmentDropRules.luau`) so dungeon field mobs and bosses directly drop 14-slot Weapons, Armor parts, and Accessories with rolled Grade (1–5) and Slot-Identity affixes, scaled by SkillTree `MagicFindPct`, protected by an Equipment Inventory cap + auto/batch dismantle, and wired into `DungeonRuntimeAdapter` and `EquipmentRuntimeAdapter`.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/EquipmentDropRules.luau` *(new pure loot roller)*
- `tests/unit/EquipmentDropRules.spec.luau` *(new)*
- `src/ReplicatedStorage/Shared/Rules/LobbyBroadcastRules.luau` *(extend `DropKind` to accept `"Weapon" | "Armor"` alongside `"Accessory" | "CaptureCage" | "Item"`)*
- `src/ServerScriptService/Server/Domain/EquipmentSessionDomain.luau` *(add `grantDroppedEquipment` enforcing `EquipInventoryMaxTotal` cap, returning `"EquipmentInventoryFull"` cleanly)*
- `src/ServerScriptService/Server/Adapters/EquipmentRuntimeAdapter.luau` *(add `tryGrantFieldDrops(userId, floorNumber, killCount)` and `grantBossDrops(userId, floorNumber, bossMonsterId)` returning granted drop metadata + `inventoryFull`; keep legacy `grantBossAccessory` intact for compatibility)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(call `tryGrantFieldDrops` on field mob kills, replace single `grantBossAccessory` call on boss kill with `grantBossDrops`, broadcast Grade >= `LobbyDropBroadcastMinGrade` Weapons/Armors/Accessories to 1F Lobby, and keep Capture Cage + material drops intact)*
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` *(add `FieldMobEquipDropChance=0.12` and `BossEquipDropCount=2`; `EquipInventoryMaxTotal=200` already exists — run `scripts/sync-content.ps1`)*
- Update `tests/unit/EquipmentSessionDomain.spec.luau` and `tests/unit/EquipmentDismantleAndBroadcast.spec.luau`.

### Out of Scope (Do NOT touch)
- `DataConfig.luau` schema or migrations (`TASK-069`).
- `SkillTreeRules.luau` (`TASK-070`).
- Runtime combat/idle stat effects (`TASK-072`).
- Client HUD redesign (`TASK-073`; reuse existing loot toast / broadcast remotes).

## 3. Reference (Optional — KDS Reuse)
- Builds on `EquipmentAffixRules` (`TASK-068`), `LobbyBroadcastRules` (rare drop announcements), and `DismantleRules` (existing gear dismantling).

## 4. Specification & Data Contracts

### 4.1 Pure Loot Roller (`EquipmentDropRules.luau`)
```luau
export type DropSource = "FieldMob" | "Boss"
export type DroppedGearCategory = "Weapon" | "Armor" | "Accessory"

export type WeaponDropTemplate = {
	id: number,
	weaponType: CraftingRules.WeaponType,
	tier: number,
	baseDamage: number,
	nameKey: string?,
	fixedBaseOverrides: { [EquipmentAffixRules.ContinuousStatKey]: number }?,
}

export type ArmorDropTemplate = {
	id: number,
	slot: CraftingRules.ArmorSlot,
	setId: number,
	tier: number,
	bonusHP: number,
	bonusDefense: number?,
	bonusDamage: number,
	nameKey: string?,
	fixedBaseOverrides: { [EquipmentAffixRules.ContinuousStatKey]: number }?,
}

export type AccessoryDropTemplate = {
	id: number,
	slot: AccessoryDropRules.AccessoryTemplateSlot,
	tier: number?,
	sourceBossId: number,
	dropWeight: number,
	nameKey: string?,
}

export type DropRollInput = {
	source: DropSource,
	floor: number,                     -- 1..15 (maps to targetTier = math.max(1, math.ceil(floor / 3)))
	bossId: number?,                   -- optional Boss MonsterId for boss-specific accessory bias (2x weight for matching sourceBossId, fallback to all)
	magicFindBonus: number?,           -- from SkillTree (0..0.50+, clamped >= 0)
	baseDropChance: number?,           -- default 0.12 for FieldMob, 1.0 for Boss
	weaponTemplates: { WeaponDropTemplate },
	armorTemplates: { ArmorDropTemplate },
	accessoryTemplates: { AccessoryDropTemplate },
	gradeStatMultById: { [number]: number },
}

export type DroppedGear = {
	category: DroppedGearCategory,
	templateId: number,
	nameKey: string?,
	weapon: CraftingRules.WeaponInstance?,
	armor: CraftingRules.ArmorInstance?,
	accessory: AccessoryDropRules.AccessoryInstance?,
	gradeId: number,
}

-- Single drop roll (returns nil on FieldMob miss or when all template pools are empty).
function EquipmentDropRules.rollDrop(
	input: DropRollInput,
	uid: string,
	rng: () -> number
): DroppedGear?

-- Multi-drop helper (e.g. BossEquipDropCount = 2, or FieldMob kill batch).
function EquipmentDropRules.rollDrops(
	input: DropRollInput,
	count: number,
	nextUid: (category: DroppedGearCategory) -> string,
	rng: () -> number
): { DroppedGear }
```
1. **Drop Chance with `MagicFindPct`**:
   - For `"FieldMob"`: `effectiveChance = math.clamp((baseDropChance or 0.12) * (1 + magicFind), 0, 0.75)`. If `rng() >= effectiveChance`, return `nil`.
   - For `"Boss"`: always rolls `BossEquipDropCount` (default `2`) drops per participant on boss kill (chance check bypassed when `source == "Boss"`).
2. **Category Weights**:
   - `"FieldMob"`: `Weapon = 20`, `Armor = 65`, `Accessory = 15` (so 8 armor slots + weapons flow generously in Hack-and-Slash fields).
   - `"Boss"`: `Weapon = 25`, `Armor = 35`, `Accessory = 40` (primary source of `Necklace / Earring / Ring / Charm` chase loot).
   - Skip any category whose template list is empty; if all 3 lists are empty, return `nil` safely.
3. **Grade Weights Scaled by `MagicFindPct` & `DropSource`**:
   - Base FieldMob weights: `1:52, 2:28, 3:13, 4:5.5, 5:1.5`.
   - Base Boss weights: `1:20, 2:30, 3:26, 4:16, 5:8`.
   - `magicFind` boosts higher-grade weights deterministically: `weight[g] *= (1 + magicFind * (g - 1) * 0.5)` for `g = 2..5` (Common `g=1` unchanged).
4. **Tier & Affix Generation (Avoid Double Tier-Scaling!)**:
   - Filter templates to `(t.tier or 1) <= targetTier` (fallback to all templates of that category if empty), preferring highest available tier (`weight = 3` for `tier == maxAvailableTier`, `1` for lower). For `Accessory`, multiply by `math.max(1, t.dropWeight)` (and `2x` bias when `bossId ~= nil and t.sourceBossId == bossId`).
   - **Fixed Base Normalization**: When `template.fixedBaseOverrides` is already provided (e.g. `EquipmentTableLoader`'s `entry.recipe.fixedBaseOverrides`, already normalized by `/ 1.5^(tier - 1)`), pass it directly to `EquipmentAffixRules.rollAffixes`. Otherwise derive Tier-1 normalized overrides (`value / (1.5 ^ (tier - 1))`) from `baseDamage` (Weapon) or `bonusHP` / `bonusDefense` / `bonusDamage` (Armor) so Tier >= 2 sheet values are NEVER double-scaled.
   - **Accessory Legacy Totals**: Mirror `AttackPower` -> `damage`, `MaxHP` -> `hp`, `CritRate` -> `criRate` (clamped `<= 1`) onto `AccessoryInstance` (matching `AccessoryDropRules.rollBossDrop`) so `DataConfig.check` and legacy UI stay valid.
   - Do NOT mutate caller input tables.

### 4.2 Inventory Cap Guard (`EquipmentSessionDomain.grantDroppedEquipment`)
```luau
function EquipmentSessionDomain.grantDroppedEquipment(
	profile: DataConfig.PlayerProfile,
	dropped: EquipmentDropRules.DroppedGear,
	maxTotalGear: number?
): (boolean, DataConfig.PlayerProfile | string)
```
- Computes `total = #profile.weapons + #profile.armors + #profile.accessories`.
- Default `maxTotalGear` is `200` (sanitized positive integer). If `total >= cap`, returns `false, "EquipmentInventoryFull"` without mutating `profile`.
- Validates that the matching item (`dropped.weapon`, `dropped.armor`, or `dropped.accessory`) is present and has a non-empty `uid`, deep-copies it (including `affixes`) into the cloned profile's matching list, and returns `true, nextProfile`.

### 4.3 Runtime Wiring (`DungeonRuntimeAdapter`, `EquipmentRuntimeAdapter` & `LobbyBroadcastRules`)
- **`EquipmentRuntimeAdapter`**:
  - Read `FieldMobEquipDropChance` (default `0.12`), `BossEquipDropCount` (default `2`), and `EquipInventoryMaxTotal` (default `200`) from `ConstDataSheet` in `init()`.
  - Resolve the player's `magicFindBonus` from `EquipmentSessionDomain.resolveCombatStats(...)`.
  - Expose:
    - `EquipmentRuntimeAdapter.tryGrantFieldDrops(userId: number, floorNumber: number, killCount: number): ({ GrantedGearDrop }, boolean)` — rolls `killCount` independent FieldMob drops, applies `grantDroppedEquipment` in memory, commits once + `pushState(userId)` if any gear was granted, and sends a lightweight `EquipmentStateSync` notice (`lastAction = "DiabloDrop"`, `inventoryFull = true`) if any rolled drop was blocked by cap.
    - `EquipmentRuntimeAdapter.grantBossDrops(userId: number, floorNumber: number, bossMonsterId: number): ({ GrantedGearDrop }, boolean)` — rolls `BossEquipDropCount` (`2`) Boss drops, commits once + `pushState(userId)` (or sends `inventoryFull = true` notice if capped).
    - Keep `EquipmentRuntimeAdapter.grantBossAccessory` intact for backward compatibility.
- **`DungeonRuntimeAdapter`**:
  - On field mob kills (`applyPlayerMobCleave`, when `outcome.killedCount > 0`): call `EquipmentRuntimeAdapter.tryGrantFieldDrops(player.UserId, floorNumber, outcome.killedCount)`. Broadcast any Grade >= `LobbyDropBroadcastMinGrade` drops to 1F Lobby and include `droppedGear` / `equipInventoryFull` in `fieldLootEvent` payload.
  - On boss kill (`applyPlayerBossHit`, `outcome.bossKilled`): for each active encounter participant, replace the legacy single `EquipmentRuntimeAdapter.grantBossAccessory` call with `EquipmentRuntimeAdapter.grantBossDrops(userId, floorNumber, floorCfg.bossMonsterId)`. Populate `payload.droppedGear` (and preserve `payload.accessory` with the first dropped accessory if any, for legacy HUD compatibility) and broadcast Grade >= `LobbyDropBroadcastMinGrade` gear drops alongside Capture Cages & materials.
  - Never crash or block boss rewards / Capture Cage carry when equipment inventory is full.
- **`LobbyBroadcastRules`**:
  - Extend `DropKind = "Accessory" | "CaptureCage" | "Item" | "Weapon" | "Armor"` so Legendary/Mythic Weapon and Armor drops pass `buildBroadcasts` cleanly.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `EquipmentDropRules.spec.luau` covers:
  1. FieldMob miss vs hit roll with `magicFindBonus` scaling and `0.75` cap.
  2. Boss guaranteed drops across all 3 categories (`Weapon`, `Armor`, `Accessory` including `Charm`) with valid Slot-Identity `affixes` and mirrored Accessory totals (`damage`/`hp`/`criRate`).
  3. Higher `magicFindBonus` monotonically increases Legendary/Mythic share across deterministic sample sweeps.
  4. Tier >= 2 Armor/Weapon drops do NOT double-scale fixed base stats (both with pre-normalized `fixedBaseOverrides` and raw sheet bases).
  5. Empty template fallback safety and zero mutation of inputs.
- [x] `EquipmentSessionDomain.spec.luau` verifies `grantDroppedEquipment` accepts under cap (deep-copying `affixes`) and rejects with `"EquipmentInventoryFull"` at cap (`200`).
- [x] `EquipmentDismantleAndBroadcast.spec.luau` verifies `LobbyBroadcastRules` accepts Grade >= 4 `"Weapon"` and `"Armor"` drops alongside existing kinds.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` and `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` both exit 0.
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 5.1 Completion Note (Cursor Solo, 2026-12-15)
- `sync-content.ps1` -> `320 keys` (no new strings). `verify.ps1` -> `PASS 529/529 (70 files)`.
- `ConstDataSheet` adds `FieldMobEquipDropChance=0.12` and `BossEquipDropCount=2`. Field kills roll that chance times `(1 + MagicFind)`, capped at `0.75`. Boss kills roll 2 gear drops per hunter with no chance check.
- `grantDroppedEquipment` deep-copies affixes and returns `"EquipmentInventoryFull"` at 200 combined weapons, armor, and accessories. A full bag does not block Capture Cage carry, materials, gold, or hunter exp. `grantBossAccessory` is still in place.
- Sheet bases already normalized by `EquipmentTableLoader` are passed through. Raw tier 2+ bases are divided by `1.5^(tier-1)` before the affix roll. Lobby broadcasts now accept Grade >= 4 Weapon and Armor as well as accessories.
- Not added: a new auto-dismantle path. Existing `DismantleGear` / `DismantleGearByGrade` stay as they are. Combat and idle stat runtime stays `TASK-072`. The 14-slot HUD stays `TASK-073`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-071.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
After editing ConstDataSheet.xlsx, run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1`.
Then run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, update TASK-071.md and Section 6 of docs/CURSOR_SOLO_PROTOCOL.md, and report changed files and test summary concisely.
```
