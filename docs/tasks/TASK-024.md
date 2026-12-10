# TASK-024: Phase 1-A DataConfig Schema v4, Capture Cage Carry/Lock Rules, Dismantle Rules & Pen Best Deploy

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok4.7 High` *(100% pure Luau + explicit type contracts & Lune tests — ideal fit for default model)*
- **Status**: DONE
- **Pillar**: Idle / Infra (Phase 1-A of `docs/ROADMAP_V1.md`)

## 1. Goal (1-2 sentences)
Upgrade `DataConfig` to Schema v4 (persisting `carryingCage`, `cageInventory`, and optional `locked` flags on monsters/equipment with lossless `v3 -> v4` migration) and implement the pure Luau rule modules for Capture Cage carrying & Dungeon/PVP entry locks, Monster/Equipment dismantling, and one-click Pen Best Deploy.

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Rules/CageCarryRules.luau`
  - 100% pure Luau `--!strict` module governing `CarryingCage` state transitions, Dungeon/PVP entry block checks, placing a carried cage into a Pen slot, storing a carried cage into `cageInventory`, and moving a stored cage from `cageInventory` into a Pen slot.
- `src/ReplicatedStorage/Shared/Rules/DismantleRules.luau`
  - 100% pure Luau `--!strict` module computing Monster dismantle Gold refunds (`PenGoldPerSec * Grade.PenGoldMult * monsterDismantleGoldSec`) and Equipment dismantle Gold/Material refunds, plus single & grade-batch dismantle helpers with strict protection for deployed/equipped/locked entries.
- `tests/unit/SchemaV4AndCarryDismantle.spec.luau`
  - Lune unit tests covering `DataConfig` v4 validation, `v1 -> v2 -> v3 -> v4` migration, `CageCarryRules` (carry/place/store/entry-lock edge cases), `DismantleRules` (monster & gear single/batch/locked/equipped/deployed protection), and `PenIdleRules.deployBest`.

### Modify
- `src/ServerScriptService/Server/Core/DataConfig.luau`
  - Add `export type ProfileCarriedCage` and `export type ProfileStoredCage`.
  - Add optional `locked: boolean?` to `ProfileMonster`, `ProfileWeapon`, `ProfileArmor`, `ProfileAccessory`.
  - Add `carryingCage: ProfileCarriedCage?` and `cageInventory: { ProfileStoredCage }` to `PlayerProfile`.
  - Bump `schemaVersion` from `3` to `4`, update `DataConfig.default`, `DataConfig.check`, and append `migrations[3]` (`migrateV3ToV4`, `backwardsCompatible = false`).
- `src/ReplicatedStorage/Shared/Rules/PenIdleRules.luau`
  - Add optional `locked: boolean?` to `MonsterInstance` (preserved across `copyMonster`).
  - Add `PenIdleRules.deployBest(state, config)` returning a new `PenState` that fills up to `penSlots` with the highest-income (`PenGoldPerSec * Grade.PenGoldMult`) monsters across `deployedMonsters` + `inventoryMonsters` (deterministic tie-break: higher `gradeId`, then lower `uid`), placing remaining monsters into `inventoryMonsters`.
- `src/ServerScriptService/Server/Domain/IdleSessionDomain.luau`
  - Update `cloneProfile(profile)` and `copyMonsters(list)` to deep-copy `carryingCage`, `cageInventory`, and optional `locked` flags on monsters/weapons/armors/accessories without mutating input tables.
- `tests/unit/AtlasLayoutRules.spec.luau`, `tests/unit/EquipmentSessionDomain.spec.luau`, `tests/unit/SettingsSessionDomain.spec.luau`
  - Update existing `schemaVersion == 3` assertions to `4` while keeping full `v1 -> v2 -> v3 -> v4` migration checks intact.

### Out of Scope (Do NOT touch)
- Roblox Adapters (`IdleLoopAdapter`, `DungeonRuntimeAdapter`, `EquipmentRuntimeAdapter`, `CombatRuntimeAdapter`, `LobbyWhiteboxAdapter`).
- Client scripts & UI controllers (`src/StarterPlayer/`).
- Excel `.xlsx` files, `WildHunter.csv`, `RemoteNames.luau`, `ServerBootstrap.server.luau`.

## 3. Architecture & Safety Constraints
- **Pure Logic Boundary**: Every created/modified file MUST remain 100% pure Luau with `--!strict` (ZERO `game`, `workspace`, `Players`, `RunService`, `Instance`, `task`, `typeof`). `DataConfig.luau` MUST remain standalone with zero `require`s.
- **Immutability**: No rule or migration function may mutate caller-provided tables.
- **Dual-Require Compatibility**: New modules under `Shared/Rules/` MUST follow the established `if script then require(...) else loadModule(...)` pattern so they run cleanly in both Roblox Studio and Lune.
- **BigNumber Safety**: All Gold calculations in `DismantleRules` MUST use `BigNumberRules.add` / `BigNumberRules.clamp` (never produce `NaN`, `math.huge`, or values above `1e250`).

## 4. Specification & Data Contracts

### 4.1 `src/ServerScriptService/Server/Core/DataConfig.luau` (Schema v4)
```luau
export type ProfileCarriedCage = {
	uid: string,
	eggId: number,
	acquiredAt: number,
	sourceFloor: number,
}

export type ProfileStoredCage = {
	uid: string,
	eggId: number,
	acquiredAt: number,
	locked: boolean?,
}
```
- Optional `locked: boolean?` on `ProfileMonster`, `ProfileWeapon`, `ProfileArmor`, `ProfileAccessory` validates as `value.locked == nil or type(value.locked) == "boolean"`.
- `carryingCage`: validates as `nil` OR table with non-empty `uid: string`, positive int `eggId`, finite `acquiredAt >= 0`, positive int `sourceFloor` (`1..15`).
- `cageInventory`: validates as array of `ProfileStoredCage` (`uid ~= ""`, positive int `eggId`, finite `acquiredAt >= 0`, optional boolean `locked`).
- `DataConfig.default`: `schemaVersion = 4`, `carryingCage = nil`, `cageInventory = {}`.
- `migrations[3]` (`migrateV3ToV4`, `backwardsCompatible = false`): deep-clones v3 data, sets `schemaVersion = 4`, keeps valid `carryingCage` (or `nil`), keeps valid `cageInventory` (or `{}`), preserves all existing fields without mutating input.

### 4.2 `src/ReplicatedStorage/Shared/Rules/CageCarryRules.luau`
```luau
export type CarriedCage = {
	uid: string,
	eggId: number,
	acquiredAt: number,
	sourceFloor: number,
}

export type StoredCage = {
	uid: string,
	eggId: number,
	acquiredAt: number,
	locked: boolean?,
}

export type EntryBlockReason = "CarryingCage" | "CageInventoryFull"

local CageCarryRules = {}

function CageCarryRules.isCageInventoryFull(cageInventory: { StoredCage }, maxSlots: number): boolean
function CageCarryRules.getEntryBlockReason(
	carryingCage: CarriedCage?,
	cageInventory: { StoredCage },
	maxSlots: number
): EntryBlockReason?
function CageCarryRules.canEnterDungeon(carryingCage: CarriedCage?, cageInventory: { StoredCage }, maxSlots: number): (boolean, EntryBlockReason?)
function CageCarryRules.canEnablePvp(carryingCage: CarriedCage?, cageInventory: { StoredCage }, maxSlots: number): (boolean, EntryBlockReason?)
function CageCarryRules.startCarry(
	currentCarried: CarriedCage?,
	uid: string,
	eggId: number,
	acquiredAt: number,
	sourceFloor: number
): (boolean, CarriedCage?, string?)
function CageCarryRules.storeCarriedCage(
	carryingCage: CarriedCage?,
	cageInventory: { StoredCage },
	maxSlots: number
): (boolean, { StoredCage }, string?)
function CageCarryRules.takeStoredCage(
	cageInventory: { StoredCage },
	uid: string
): (boolean, StoredCage?, { StoredCage }, string?)
```
- **Rules & Edge Cases**:
  1. `getEntryBlockReason` checks `carryingCage ~= nil` first (`"CarryingCage"`), then `#cageInventory >= maxSlots` (`"CageInventoryFull"`).
  2. `canEnterDungeon` and `canEnablePvp` both return `(false, reason)` whenever `getEntryBlockReason(...) ~= nil`.
  3. `startCarry` fails with `"AlreadyCarryingCage"` if `currentCarried ~= nil`, and rejects invalid `uid` / non-positive `eggId` / `sourceFloor < 1 or sourceFloor > 15` / `NaN` or negative `acquiredAt`.
  4. `storeCarriedCage` fails if `carryingCage == nil` (`"NoCarriedCage"`) or `#cageInventory >= maxSlots` (`"CageInventoryFull"`), or duplicate `uid`.
  5. `takeStoredCage` removes only the matching `uid` (rejecting `"CageLocked"` if `entry.locked == true` is NOT blocked for placing into Pen — placing a locked cage into Pen is allowed; only dismantling/deleting respects `locked`).

### 4.3 `src/ReplicatedStorage/Shared/Rules/DismantleRules.luau`
```luau
export type MaterialRefund = {
	itemId: number,
	count: number,
}

export type MonsterDismantleConfig = {
	monsterDismantleGoldSec: number,
	grades: { [number]: { penGoldMult: number } },
	monsters: { [number]: { penGoldPerSec: number } },
}

export type EquipDismantleConfig = {
	goldRatio: number,           -- e.g. 0.35
	matRatio: number,            -- e.g. 0.50
	accessoryBaseGold: number,   -- e.g. 250
	grades: { [number]: { equipStatMult: number } },
}

export type MonsterDismantleResult = {
	remainingInventory: { any },
	dismantledUids: { string },
	goldGained: number,
	skippedCount: number,
}

local DismantleRules = {}

function DismantleRules.computeMonsterRefundGold(monsterId: number, gradeId: number, config: MonsterDismantleConfig): number
function DismantleRules.dismantleMonsters(
	inventoryMonsters: { any },
	deployedMonsters: { any },
	targetUids: { string },
	config: MonsterDismantleConfig
): (boolean, MonsterDismantleResult, string?)
function DismantleRules.dismantleMonstersByMaxGrade(
	inventoryMonsters: { any },
	deployedMonsters: { any },
	maxGradeId: number,
	config: MonsterDismantleConfig
): (boolean, MonsterDismantleResult, string?)
function DismantleRules.computeCraftedEquipRefund(
	craftGold: number,
	craftMats: { MaterialRefund },
	config: EquipDismantleConfig
): (number, { MaterialRefund })
function DismantleRules.computeAccessoryRefundGold(
	gradeId: number,
	floorTier: number,
	config: EquipDismantleConfig
): number
```
- **Rules & Edge Cases**:
  1. `dismantleMonsters` and `dismantleMonstersByMaxGrade` NEVER dismantle any monster whose `uid` exists in `deployedMonsters` or whose `locked == true`.
  2. Duplicate UIDs in `targetUids` are deduplicated so the same monster can never be refunded twice.
  3. If 0 eligible monsters match, return `(false, result, "NothingToDismantle")` with unchanged cloned inventory and `goldGained = 0`.
  4. `computeCraftedEquipRefund` floors each refunded material count (`math.floor(count * matRatio)`) and omits entries whose floored count is `0`; Gold refund is `math.floor(craftGold * goldRatio)` clamped via `BigNumberRules`.
  5. `computeAccessoryRefundGold` returns `math.floor(accessoryBaseGold * equipStatMult * math.max(1, floorTier))` clamped via `BigNumberRules`.
  6. Reject `NaN`, `math.huge`, negative ratios, or `maxGradeId` outside `1..5`.

### 4.4 `PenIdleRules.deployBest(state, config)`
- Pools `state.deployedMonsters` + `state.inventoryMonsters`, computes each monster's `penGoldPerSec * penGoldMult`, sorts descending by income (tie-break: higher `gradeId`, then lexicographically smaller `uid`), moves the top `math.min(penSlots, #pool)` into `deployedMonsters`, and puts the rest into `inventoryMonsters`.
- Preserves `locked` flag on every monster and never mutates `state`.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/SchemaV4AndCarryDismantle.spec.luau` passes all assertions:
  - `DataConfig` v4 default passes `DataConfig.check`; sequential `v1 -> v2 -> v3 -> v4` migration passes `DataConfig.check`; corrupted `carryingCage` / `cageInventory` / `locked` values fail `DataConfig.check`.
  - `CageCarryRules`: carry start, duplicate carry reject, Dungeon & PVP blocked when carrying OR when `cageInventory` is full, store frees carry state, take removes exact cage.
  - `DismantleRules`: single & batch monster dismantle refunds expected Gold, protects deployed & locked monsters, deduplicates target UIDs, crafted equipment & accessory refunds compute accurately without NaN/overflow.
  - `PenIdleRules.deployBest`: picks highest Gold/sec beasts up to `penSlots`, preserves `locked` flags, deterministic tie-breaking, zero input mutation.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + Excel/Localization checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `DataConfig.luau`, `Shared/Rules/`, or `Server/Domain/`.
