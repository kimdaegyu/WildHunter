# TASK-028: Equipment Dismantle, Lock Protection, Monster Dismantle Remotes & Boss Drop Lobby Broadcast

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(clear pure-domain contracts + thin server adapter wiring; no complex combat physics or client UI layout)*
- **Status**: DONE
- **Pillar**: Idle / BossAction (Phase 2-A of `docs/ROADMAP_V1.md`)

## 1. Goal (1-2 sentences)
Complete the V1 server & domain backend for **Gear Dismantle + Lock Protection** (`EquipmentSessionDomain` + `EquipmentRuntimeAdapter`), wire the existing **Monster Lock & Dismantle** domain transitions into `IdleLoopAdapter` remotes, and add server-wide **1F Lobby Rare Drop Broadcasts** (`LobbyDropBroadcast` for `gradeId >= LobbyDropBroadcastMinGrade`, default `4 = Legendary` / `5 = Mythic`) whenever any player obtains a rare Boss drop.

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Rules/LobbyBroadcastRules.luau`
  - 100% pure Luau (`--!strict`, ZERO Roblox globals) that filters, sanitizes, and orders Boss drop candidates (`Accessory` / `CaptureCage` / `Item`) against `LobbyDropBroadcastMinGrade` (default `4`).
- `tests/unit/EquipmentDismantleAndBroadcast.spec.luau`
  - Pure Lune unit tests covering `EquipmentSessionDomain` lock toggle, single/multi gear dismantle, grade-batch gear dismantle, equipped/locked protection, crafted gold+material & accessory floor-scaled refunds, `DataConfig.check` validity, and `LobbyBroadcastRules` threshold/filtering/ordering.

### Modify
- `src/ReplicatedStorage/Shared/Config/RemoteNames.luau`
  - Add `LobbyDropBroadcast = "LobbyDropBroadcast"`.
- `src/ServerScriptService/Server/Domain/EquipmentSessionDomain.luau`
  - Preserve optional `locked: boolean?` inside `copyWeapon`, `copyArmor`, and `copyAccessory` so lock flags are never dropped on clone/craft/resolve.
  - Export `GearCategory`, `GearDismantleResult`, `buildDismantleConfig`, `setGearLocked`, `dismantleGear`, and `dismantleGearByMaxGrade`.
- `src/ServerScriptService/Server/Adapters/EquipmentRuntimeAdapter.luau`
  - Load `EquipDismantleGoldRatio` / `EquipDismantleMatRatio` / `AccessoryDismantleBaseGold` from `ConstDataSheet` and `floorByBossId` from `DungeonDataSheet` inside `init()`.
  - Add rate-limited `EquipmentAction` handlers: `"SetGearLocked"`, `"DismantleGear"`, `"DismantleGearByGrade"`.
  - Include optional `dismantleResult` in `EquipmentStateSync` (`fireResult`) payload when dismantling succeeds.
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
  - Wire existing `IdleSessionDomain` monster lock/dismantle actions into `IdleAction` + `RequestGate`: `"SetMonsterLocked"`, `"DismantleMonsters"`, `"DismantleMonstersByGrade"`.
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
  - Ensure `RemoteNames.LobbyDropBroadcast` RemoteEvent in `ReplicatedStorage.Remotes`, read `LobbyDropBroadcastMinGrade` (default `4`) from `ConstDataSheet`, and load `EggDataSheet` / `AccessoryDataSheet` / `ItemDataSheet` presentation lookups (`nameKey`, `gradeId`).
  - On Boss kill (`applyPlayerBossHit` -> `if outcome.bossKilled`), run `LobbyBroadcastRules.buildBroadcasts` over each participant's dropped accessory, capture cages (`carriedEggId` + `placedEggIds`), and items, and send matching entries via `LobbyDropBroadcast:FireClient(lobbyPlayer, entry)` to all connected players currently in the **1F Lobby** (`world.playerFloor[player.UserId] == nil`).

### Out of Scope (Do NOT touch)
- Client UI controllers (`IdleHudController`, `EquipmentHudController`, `PenRosterController`, `DungeonHudController`, `PenWorldController`, `LobbySignboardController`) — production Broadcast Toast and Dismantle/Lock UI modals land in Phase 5 (`TASK-035` / `TASK-036`).
- `DataConfig.luau`, `DismantleRules.luau`, `CageCarryRules.luau`, `IdleSessionDomain.luau`, `PenWorldRules.luau`, `LobbyWhiteboxAdapter.luau`.
- Excel `.xlsx` files and `src/localization/WildHunter.csv` (no new player-facing UI strings in this backend task).

## 3. Architecture & Safety Constraints
- **Pure Logic Boundary**: `LobbyBroadcastRules.luau` and `EquipmentSessionDomain.luau` MUST remain 100% pure Luau with `--!strict` (ZERO Roblox globals) and NEVER mutate caller tables.
- **Strict Protection Invariant**: Equipped gear (`equippedWeaponUid`, any value in `equippedArmor`, any value in `equippedAccessories`) and any entry with `locked == true` MUST NEVER be dismantled — neither by explicit UID nor by grade-batch dismantle.
- **No Unbounded Remote Payloads**: Server handlers receiving `uids` / `monsterUids` arrays MUST reject non-tables and cap/reject arrays exceeding `100` entries, rejecting non-string or oversized (`> 80` char) UIDs safely without throwing.
- **1F Lobby Broadcast Scoping**: `LobbyDropBroadcast` fires ONLY to players whose `userId` is NOT currently inside a dungeon floor (`world == nil or world.playerFloor[player.UserId] == nil`) so dungeon/boss combat HUDs are never distracted.

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Rules/LobbyBroadcastRules.luau`
```luau
--!strict
local LobbyBroadcastRules = {}

export type DropKind = "Accessory" | "CaptureCage" | "Item"

export type DropBroadcastCandidate = {
	playerName: string,
	dropKind: DropKind,
	itemNameKey: string,
	gradeId: number,
	floorNumber: number,
}

export type DropBroadcastEntry = {
	playerName: string,
	dropKind: DropKind,
	itemNameKey: string,
	gradeId: number,
	floorNumber: number,
}

function LobbyBroadcastRules.sanitizeMinGrade(value: number?): number
function LobbyBroadcastRules.shouldBroadcast(gradeId: number, minGrade: number?): boolean
function LobbyBroadcastRules.buildBroadcasts(
	candidates: { DropBroadcastCandidate },
	minGrade: number?
): { DropBroadcastEntry }

return LobbyBroadcastRules
```

#### Rules
1. **`sanitizeMinGrade(value)`**: If finite number, floor and clamp to `1..5`; otherwise default `4` (`Legendary`).
2. **`shouldBroadcast(gradeId, minGrade?)`**: Returns `true` iff `gradeId` is a finite integer in `1..5` and `gradeId >= sanitizeMinGrade(minGrade)`.
3. **`buildBroadcasts(candidates, minGrade?)`**:
   - Accepts only valid `dropKind` (`"Accessory" | "CaptureCage" | "Item"`), trimmed non-empty `playerName` and `itemNameKey`, and `shouldBroadcast(gradeId, minGrade) == true`.
   - Clamps `floorNumber` to a positive integer (`math.max(1, math.floor(floorNumber))`, fallback `1`).
   - Returns a new table sorted by `gradeId` descending (Mythic before Legendary), preserving original input order on ties.

### 4.2 `src/ServerScriptService/Server/Domain/EquipmentSessionDomain.luau`
Add the following types and exported functions (preserving all existing APIs):
```luau
export type GearCategory = "Weapon" | "Armor" | "Accessory"

export type GearDismantleResult = {
	category: GearCategory,
	dismantledUids: { string },
	goldGained: number,
	materialRefunds: { DismantleRules.MaterialRefund },
	skippedCount: number,
}

function EquipmentSessionDomain.buildDismantleConfig(
	data: EquipmentTableLoader.LoadedEquipmentData,
	consts: { { [string]: string } }?
): DismantleRules.EquipDismantleConfig

function EquipmentSessionDomain.setGearLocked(
	profile: DataConfig.PlayerProfile,
	category: GearCategory,
	uid: string,
	locked: boolean
): (boolean, DataConfig.PlayerProfile | string)

function EquipmentSessionDomain.dismantleGear(
	profile: DataConfig.PlayerProfile,
	data: EquipmentTableLoader.LoadedEquipmentData,
	category: GearCategory,
	targetUids: { string },
	dismantleCfg: DismantleRules.EquipDismantleConfig,
	floorByBossId: { [number]: number }?
): (boolean, DataConfig.PlayerProfile | string, GearDismantleResult?)

function EquipmentSessionDomain.dismantleGearByMaxGrade(
	profile: DataConfig.PlayerProfile,
	data: EquipmentTableLoader.LoadedEquipmentData,
	category: GearCategory,
	maxGradeId: number,
	dismantleCfg: DismantleRules.EquipDismantleConfig,
	floorByBossId: { [number]: number }?
): (boolean, DataConfig.PlayerProfile | string, GearDismantleResult?)
```

#### Rules
1. **Preserve `locked` on Copy**: Update `copyWeapon`, `copyArmor`, `copyAccessory` to copy `locked` when `type(item.locked) == "boolean"`.
2. **`buildDismantleConfig(data, consts?)`**:
   - Read optional `ConstDataSheet` keys with V1 defaults: `EquipDismantleGoldRatio = 0.35`, `EquipDismantleMatRatio = 0.50`, `AccessoryDismantleBaseGold = 250`.
   - Build `grades[gradeId] = { equipStatMult = mult }` from `data.gradeStatMultById`.
3. **`setGearLocked(profile, category, uid, locked)`**:
   - Reject invalid category -> `(false, "InvalidCategory")`, empty/non-string `uid` -> `(false, "InvalidUid")`, non-boolean `locked` -> `(false, "InvalidLocked")`.
   - Locate `uid` in `profile.weapons` / `profile.armors` / `profile.accessories`; if missing -> `(false, "ItemNotOwned")`.
   - Clone profile, set `item.locked = locked`, return `(true, nextProfile)`.
4. **`dismantleGear(profile, data, category, targetUids, dismantleCfg, floorByBossId?)`**:
   - Validate `category` (`"InvalidCategory"`).
   - Build equipped UID set for that category:
     - `"Weapon"`: `{ [profile.equippedWeaponUid] = true }` (when string)
     - `"Armor"`: all string values in `profile.equippedArmor`
     - `"Accessory"`: all string values in `profile.equippedAccessories`
   - Iterate `targetUids` (deduplicated via `seen[uid]`):
     - Invalid/empty string -> `skippedCount += 1`.
     - Not found, `item.locked == true`, or `equipped[uid] == true` -> `skippedCount += 1`.
     - Otherwise remove from cloned list, compute refund via `DismantleRules`:
       - `"Weapon"` / `"Armor"`: look up catalog entry (`data.weaponsById` / `data.armorsById`); if found, `DismantleRules.computeCraftedEquipRefund(entry.recipe.craftGold, entry.recipe.craftMats, dismantleCfg)`.
       - `"Accessory"`: look up `data.accessoriesById[item.templateId]`; `floorTier = if entry ~= nil and floorByBossId ~= nil then (floorByBossId[entry.sourceBossId] or 1) else 1`; `DismantleRules.computeAccessoryRefundGold(item.gradeId, floorTier, dismantleCfg)`.
     - Accumulate `goldGained = BigNumberRules.add(goldGained, refundGold)` and merge material refunds by `itemId` (sorted ascending by `itemId`).
   - If `#dismantledUids == 0`: return `(false, "NothingToDismantle", result)` without mutating `profile`.
   - Apply `nextProfile.gold = BigNumberRules.add(nextProfile.gold, goldGained)` and `nextProfile = EquipmentSessionDomain.addMaterials(nextProfile, materialRefunds)` when `#materialRefunds > 0`.
   - Return `(true, nextProfile, result)`.
5. **`dismantleGearByMaxGrade(profile, data, category, maxGradeId, dismantleCfg, floorByBossId?)`**:
   - Validate `category` (`"InvalidCategory"`) and `maxGradeId` (integer `1..5`, else `"InvalidMaxGrade"`).
   - Collect all UIDs in the category whose `gradeId <= maxGradeId` and delegate to `dismantleGear` (which automatically skips equipped and locked entries).

### 4.3 Server Adapters
1. **`EquipmentRuntimeAdapter.luau`**:
   - In `init()`: build `dismantleConfig = EquipmentSessionDomain.buildDismantleConfig(equipmentData, TableData.rows("ConstDataSheet"))` and `floorByBossId` from `TableData.rows("DungeonDataSheet")` (`BossMonsterId -> Floor`, keeping lowest floor if duplicated).
   - Add to `RequestGate.Actions`: `SetGearLocked = 0.15`, `DismantleGear = 0.25`, `DismantleGearByGrade = 0.35`.
   - Handle in `onEquipmentAction`:
     - `"SetGearLocked"`: validate `category`, `uid` (non-empty `<= 80`), `locked` (`boolean`) -> `EquipmentSessionDomain.setGearLocked` -> `commitProfile` -> `fireResult`.
     - `"DismantleGear"`: validate `category`, `uids` (table, `1..100` entries, string `1..80`) -> `EquipmentSessionDomain.dismantleGear` -> `commitProfile` -> `fireResult` (attach `dismantleResult`).
     - `"DismantleGearByGrade"`: validate `category`, `maxGradeId` (int `1..5`) -> `EquipmentSessionDomain.dismantleGearByMaxGrade` -> `commitProfile` -> `fireResult` (attach `dismantleResult`).
2. **`IdleLoopAdapter.luau`**:
   - Add to `RequestGate.Actions`: `SetMonsterLocked = 0.15`, `DismantleMonsters = 0.25`, `DismantleMonstersByGrade = 0.35`.
   - Handle in `applyRemote`:
     - `"SetMonsterLocked"`: `monsterUid = readUid(payload.monsterUid)`, `locked = payload.locked` (`boolean`) -> `IdleSessionDomain.setMonsterLocked` -> `commitProfile` + `feedback`.
     - `"DismantleMonsters"`: validate `payload.monsterUids` (table, `1..100` valid UIDs) -> `IdleSessionDomain.dismantleMonsters` -> `commitProfile` + `feedback` (include `goldGained = result.goldGained`, `dismantledCount = #result.dismantledUids` when `ok`).
     - `"DismantleMonstersByGrade"`: validate `maxGradeId` (int `1..5`) -> `IdleSessionDomain.dismantleMonstersByMaxGrade` -> `commitProfile` + `feedback`.
3. **`DungeonRuntimeAdapter.luau`**:
   - Create/ensure `lobbyDropBroadcastEvent = ensureRemote(folder, RemoteNames.LobbyDropBroadcast)` in `ensureRemotes()`.
   - Read `broadcastMinGrade = LobbyBroadcastRules.sanitizeMinGrade(readConstOptional(constRows, "LobbyDropBroadcastMinGrade", 4))`.
   - Cache lightweight lookup tables from `EggDataSheet` (`eggId -> { nameKey, gradeId }`), `AccessoryDataSheet` (`id -> nameKey`), and `ItemDataSheet` (`id -> { nameKey, gradeId }`) during `init()`.
   - Helper `broadcastBossDropsToLobby(playerName: string, floorNumber: number, accessory: DataConfig.ProfileAccessory?, cageEggIds: { number }, items: { FieldMobDomain.ItemDrop })`:
     - Collect `DropBroadcastCandidate` list for `accessory` (if non-nil), each `eggId` in `cageEggIds`, and each `item` in `items`.
     - Filter via `LobbyBroadcastRules.buildBroadcasts(candidates, broadcastMinGrade)`.
     - For each entry, iterate `Players:GetPlayers()`; fire `lobbyDropBroadcastEvent:FireClient(p, entry)` ONLY when `p.Parent == Players` and `(world == nil or world.playerFloor[p.UserId] == nil)`.
   - Call `broadcastBossDropsToLobby` inside `applyPlayerBossHit` (`if outcome.bossKilled`) right after rolling drops for each participant (using `recipient.DisplayName ~= "" and recipient.DisplayName or recipient.Name`).

## 5. Edge Cases to Verify
1. **Equipped & Locked Gear Protection**: Attempting to dismantle an equipped weapon/armor/accessory or a `locked == true` item (directly or via `dismantleGearByMaxGrade(5)`) leaves it untouched, increments `skippedCount`, and returns `"NothingToDismantle"` if no eligible items remain.
2. **Duplicate UIDs & Material Refund Merging**: Passing `{"wpn-1", "wpn-1"}` dismantles `"wpn-1"` once (never double-refunds Gold/Materials!); dismantling multiple items that share crafting materials sums their refunded counts cleanly into `profile.materials`.
3. **`DataConfig.check` Schema v4 Validity**: Profiles returned by `setGearLocked`, `dismantleGear`, and `dismantleGearByMaxGrade` always pass `DataConfig.check(nextProfile) == true`.
4. **Broadcast Grade Threshold**: With default `minGrade = 4`, `Common(1)`, `Rare(2)`, and `Epic(3)` drops produce zero broadcasts; `Legendary(4)` and `Mythic(5)` pass through with `Mythic` ordered first.
5. **Malformed Remote Payloads**: Non-table `uids`, >100 UIDs, `NaN`/`0`/`6` `maxGradeId`, or invalid `category` fail gracefully without throwing or mutating state.

## 6. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/EquipmentDismantleAndBroadcast.spec.luau` passes all assertions (lock toggle, single/multi/grade-batch dismantle, equipped & locked guards, duplicate UID guard, accessory floor-tier refund, `DataConfig.check`, `LobbyBroadcastRules` threshold & ordering).
- [x] Existing `tests/unit/EquipmentSessionDomain.spec.luau` and `tests/unit/SchemaV4AndCarryDismantle.spec.luau` remain 100% green.
- [x] All created/modified files begin with `--!strict`, preserve pure-logic boundaries (zero Roblox globals in `Shared/Rules/` and `Server/Domain/`), and cleanly guard all Remote payloads.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
