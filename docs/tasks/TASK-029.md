# TASK-029: Zone 1 Official Balance Tables, Monster `GoldDrop` Wiring & 5m/15m/30m Economy Simulation

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(structured Excel data completion, straightforward pure-domain `GoldDrop` plumbing, and deterministic Lune balance simulation)*
- **Status**: DONE
- **Pillar**: Idle / HackAndSlash / BossAction (Phase 2-B of `docs/ROADMAP_V1.md`)

## 1. Goal (1-2 sentences)
Finalize the **Zone 1 (B1F) V1 Excel balance tables** (`ConstDataSheet` V1 keys, `MonsterDataSheet.GoldDrop`, `FacilityUpgradeDataSheet.PenPrefabName`), wire monster/boss `GoldDrop` payouts end-to-end through Pure Domain + Server Adapters, and prove the complete **5m / 15m / 30m** Zone 1 economy, farming, boss-taming, and dismantle loop via a deterministic Lune simulation suite.

## 2. Scope & Files
### Create
- `tests/sim/Zone1EconomyBalance.spec.luau`
  - Deterministic Lune verification of Zone 1 table SSOT integrity, `GoldDrop` domain transitions (`FieldMobDomain`, `DungeonRuntimeDomain`, `IdleSessionDomain.grantGold`), and an integrated **5m (300s) / 15m (900s) / 30m (1800s)** Zone 1 play-loop simulation combining Pen idle income, Training Dummy auto-mastery, B1F field farming, crafting, Boss hunting, Capture Cage carry/hatch, dismantle refunds, and Lobby rare drop broadcasts.

### Modify — Excel Data Sheets (edit `.xlsx`, then run `scripts/sync-content.ps1 -TablesOnly` to regenerate `.txt`)
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` (+ regenerated `ConstDataSheet.txt`)
  - Append the 10 V1 Production tuning keys specified in `docs/DATA_SCHEMA.md` §1 (keeping all 21 existing rows intact).
- `src/ReplicatedStorage/Shared/Table/MonsterDataSheet.xlsx` (+ regenerated `MonsterDataSheet.txt`)
  - Add `GoldDrop` column (`docs/DATA_SCHEMA.md` §9) with Zone 1 official payouts for all 4 monsters (`1`, `2`, `3`, `101`).
- `src/ReplicatedStorage/Shared/Table/FacilityUpgradeDataSheet.xlsx` (+ regenerated `FacilityUpgradeDataSheet.txt`)
  - Add `PenPrefabName` column (`docs/DATA_SCHEMA.md` §14) mapping `Pen` levels `1..10` to `PenFence_Lv1..PenFence_Lv5` (blank for `Dummy` rows), keeping all existing cost/slot/multiplier values intact.

### Modify — Pure Logic & Thin Server Adapters (`GoldDrop` Payout Wiring)
- `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau`
  - Add `goldDrop: number` to `MonsterConfig` (parsed from optional `GoldDrop` column; missing/invalid/negative falls back safely to `0`).
- `src/ServerScriptService/Server/Domain/FieldMobDomain.luau`
  - Add `totalGoldDrop: number` to `CleaveOutcome` (summed via `BigNumberRules.add` across killed field mobs; `0` on empty/non-lethal cleaves).
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau`
  - Add `goldReward: number` to `BossHitOutcome` (`monster.goldDrop` when `bossKilled == true`; `0` otherwise).
- `src/ServerScriptService/Server/Domain/IdleSessionDomain.luau`
  - Export `IdleSessionDomain.grantGold(profile, amount)` (pure, immutable, uses `BigNumberRules.add`, rejects non-finite or `<= 0` amounts).
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
  - Export `IdleLoopAdapter.grantGold(userId, amount)` delegating to `IdleSessionDomain.grantGold` -> `commitProfile` -> `pushState`.
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
  - On field mob kill (`applyPlayerCleave`): if `outcome.totalGoldDrop > 0`, call `IdleLoopAdapter.grantGold(player.UserId, outcome.totalGoldDrop)` and include `gold = outcome.totalGoldDrop` in `fieldLootEvent` payload.
  - On boss kill (`applyPlayerBossHit`): for each participant `userId`, if `outcome.goldReward > 0`, call `IdleLoopAdapter.grantGold(userId, outcome.goldReward)` and include `gold = outcome.goldReward` in `fieldLootEvent` payload.

### Out of Scope (Do NOT touch)
- Do NOT alter existing rows in `WeaponDataSheet.xlsx`, `ArmorPartDataSheet.xlsx`, `ArmorSetDataSheet.xlsx`, `AccessoryDataSheet.xlsx`, `EggDataSheet.xlsx`, `GradeDataSheet.xlsx`, `HunterLevelDataSheet.xlsx`, `ItemDataSheet.xlsx`, or `DungeonDataSheet.xlsx` — their current Zone 1 numbers are already validated and referenced by existing unit/sim tests.
- Do NOT add MHW Phase-3 combat columns (`WeaponMoveDataSheet`, `BossPatternDataSheet`, `MonsterDataSheet` Stun/Knockdown/Enrage columns) — those belong to `TASK-030`.
- Do NOT touch `src/localization/WildHunter.csv` or any Client UI controllers (no new player-facing strings or UI changes in this task).

## 3. Architecture & Safety Constraints
- **Excel-First Content Pipeline**: ALWAYS modify the `.xlsx` workbooks directly (e.g., via Python `openpyxl`) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` to regenerate `.txt` files. Never hand-edit `.txt` files directly (otherwise `sync_tables.py --check` will fail).
- **Pure Logic Boundary**: `DungeonTableLoader.luau`, `FieldMobDomain.luau`, `DungeonRuntimeDomain.luau`, and `IdleSessionDomain.luau` MUST remain 100% pure Luau with `--!strict` (ZERO Roblox globals) and NEVER mutate caller inputs.
- **BigNumber Safety**: All `GoldDrop` accumulations and `grantGold` additions MUST use `BigNumberRules.add` (clamped at `BigNumberRules.MAX_CAP`, rejecting `NaN`/`Inf`/negative values).
- **Zero Regression**: All existing 280 tests (including `IdleProgression.spec.luau`, `FieldFarming.spec.luau`, `EquipmentBuilds.spec.luau`, `EquipmentDismantleAndBroadcast.spec.luau`, `DungeonRuntimeDomain.spec.luau`, `FieldMobDomain.spec.luau`) MUST continue passing without weakening assertions.

## 4. Specification & Data Contracts

### 4.1 Excel Sheet Additions

#### A. `ConstDataSheet.xlsx` (append 10 rows)
| `Key` | `Value` | `Type` | `Desc` |
|---|---|---|---|
| `DummyAutoRadiusStuds` | `5` | `number` | `Auto-training trigger radius in studs around Training Dummy` |
| `DummyExitOffsetRightStuds` | `5` | `number` | `Rightward exit offset in studs on Space exit from Dummy training` |
| `DummyAutoAttackIntervalSec` | `0.85` | `number` | `Seconds between automatic Training Dummy strikes` |
| `CageCarryAutoReturnDelaySec` | `2.5` | `number` | `Seconds before auto-returning to 1F Lobby while carrying a Boss Capture Cage` |
| `CageInventoryMaxSlots` | `20` | `number` | `Max Capture Cages stored in cageInventory before Dungeon/PVP entry lock` |
| `LobbyDropBroadcastMinGrade` | `4` | `number` | `Minimum GradeId (4=Legendary, 5=Mythic) broadcast to 1F Lobby on Boss drop` |
| `MonsterDismantleGoldSec` | `120` | `number` | `Seconds of passive Pen income refunded when dismantling a tamed beast` |
| `EquipDismantleGoldRatio` | `0.35` | `number` | `Fraction of craftGold refunded when dismantling crafted Weapon or Armor` |
| `EquipDismantleMatRatio` | `0.5` | `number` | `Fraction of craftMats refunded (floored) when dismantling crafted gear` |
| `AccessoryDismantleBaseGold` | `250` | `number` | `Base Gold refunded when dismantling a Boss Accessory (scaled by grade & floor)` |

#### B. `MonsterDataSheet.xlsx` (add column `GoldDrop` after `HunterExp`)
| `Id` | `NameKey` | `IsBoss` | `BaseHP` | `HunterExp` | `GoldDrop` |
|---|---|---|---|---|---|
| `1` | `Monster.MossSlime.Name` | `FALSE` | `120` | `15` | `18` |
| `2` | `Monster.FangBoar.Name` | `FALSE` | `240` | `28` | `35` |
| `3` | `Monster.CaveStalker.Name` | `FALSE` | `420` | `48` | `65` |
| `101` | `Monster.AshWyvern.Name` | `TRUE` | `4500` | `350` | `450` |

#### C. `FacilityUpgradeDataSheet.xlsx` (add column `PenPrefabName` after `PenHatchSpeedMult`)
| `FacilityType` | `Level` | `PenPrefabName` |
|---|---|---|
| `Pen` | `1`, `2` | `PenFence_Lv1` |
| `Pen` | `3`, `4` | `PenFence_Lv2` |
| `Pen` | `5`, `6` | `PenFence_Lv3` |
| `Pen` | `7`, `8` | `PenFence_Lv4` |
| `Pen` | `9`, `10` | `PenFence_Lv5` |
| `Dummy` | `1` .. `10` | *(blank / `None`)* |

### 4.2 Pure Luau Type & Function Contracts

1. **`src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau`**:
   - Add `goldDrop: number` to `export type MonsterConfig`.
   - Parse with `local rawGoldDrop = readNumber(row, "GoldDrop")` -> `goldDrop = if rawGoldDrop ~= nil and rawGoldDrop > 0 then rawGoldDrop else 0`.
2. **`src/ServerScriptService/Server/Domain/FieldMobDomain.luau`**:
   - Require `BigNumberRules` via the same dual Roblox/Lune loader pattern used by `DungeonLayoutRules`.
   - Add `totalGoldDrop: number` to `export type CleaveOutcome` (`0` in `emptyCleave`).
   - Inside `applyPlayerCleave`, on each killed mob when `monster ~= nil and isFinite(monster.goldDrop) and monster.goldDrop > 0`: `totalGoldDrop = BigNumberRules.add(totalGoldDrop, monster.goldDrop)`.
3. **`src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau`**:
   - Add `goldReward: number` to `export type BossHitOutcome` (`0` in `rejectedHit` and whenever `not hitResult.bossKilled`).
   - When `hitResult.bossKilled`: `goldReward = if monster ~= nil and type(monster.goldDrop) == "number" and monster.goldDrop == monster.goldDrop and monster.goldDrop > 0 and monster.goldDrop < math.huge then monster.goldDrop else 0`.
4. **`src/ServerScriptService/Server/Domain/IdleSessionDomain.luau`**:
   ```luau
   function IdleSessionDomain.grantGold(
   	profile: DataConfig.PlayerProfile,
   	amount: number
   ): (boolean, DataConfig.PlayerProfile | string)
   ```
   - Reject non-finite or `<= 0` `amount` -> `(false, "InvalidAmount")`.
   - Clone `profile`, set `nextProfile.gold = BigNumberRules.add(nextProfile.gold, amount)`, return `(true, nextProfile)`.
5. **`src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`**:
   ```luau
   function IdleLoopAdapter.grantGold(userId: number, amount: number): boolean
   ```
   - Return `false` if session missing/closed or `IdleSessionDomain.grantGold` returns `false`; otherwise `commitProfile(session, nextProfile)`, `pushState(session)`, and return `true`.
6. **`src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`**:
   - In `applyPlayerCleave`: when `outcome.killedCount > 0` and `outcome.totalGoldDrop > 0`, call `IdleLoopAdapter.grantGold(player.UserId, outcome.totalGoldDrop)` and add `gold = outcome.totalGoldDrop` to the `fieldLootEvent` table.
   - In `applyPlayerBossHit`: inside `if outcome.bossKilled`, for each `userId` in `outcome.participantUserIds`, when `outcome.goldReward > 0`, call `IdleLoopAdapter.grantGold(userId, outcome.goldReward)` and add `gold = outcome.goldReward` to the `fieldLootEvent` table.

### 4.3 `tests/sim/Zone1EconomyBalance.spec.luau` Requirements
Write deterministic Lune tests (using a pure deterministic PRNG, never `math.random()`) covering:
1. **Zone 1 Balance SSOT Integrity**:
   - All 10 V1 `ConstDataSheet` keys exist with exact expected numeric values.
   - All `MonsterDataSheet` rows have `GoldDrop > 0`, with `MossSlime < FangBoar < CaveStalker < AshWyvern`.
   - All `FacilityUpgradeDataSheet` `Pen` rows (`1..10`) define `PenPrefabName` matching `PenWorldRules.resolvePenTier(level, row.PenPrefabName)`, and `UpgradeGoldCost`, `PenSlots`, `PenGoldMult`, `PenHatchSpeedMult`, `DummyMasteryPerHit` increase monotonically without `NaN`/`Inf`.
   - All `WeaponDataSheet`, `ArmorPartDataSheet`, `AccessoryDataSheet`, `EggDataSheet` grade/drop weight lists parse with positive total weight and valid foreign keys.
2. **GoldDrop Domain & Immutability Tests**:
   - `FieldMobDomain.applyPlayerCleave` accumulates `totalGoldDrop` accurately on kills and returns `0` on non-lethal hits without mutating input swarm.
   - `DungeonRuntimeDomain.applyBossHit` awards `goldReward == 450` only on the killing blow (`0` on non-lethal hits).
   - `IdleSessionDomain.grantGold` adds gold immutably, clamps at `BigNumberRules.MAX_CAP`, passes `DataConfig.check`, and rejects `0`, `-10`, `NaN`, `math.huge`.
3. **5m / 15m / 30m Integrated Zone 1 Economy & Farming Simulation**:
   - Simulate a realistic player starting from `DataConfig.default` across `t = 0 -> 300s (5m) -> 900s (15m) -> 1800s (30m)` using real tables and pure domains (`IdleSessionDomain`, `EquipmentSessionDomain`, `FieldMobDomain`, `DungeonRuntimeDomain`, `LobbyBroadcastRules`, `DamageRules`, `PenWorldRules`):
     - **5m (`t = 300s`)**: Starter Capture Cage (`501`) hatched and deployed, `penLevel >= 2`, `dummyLevel >= 2`, `masteryByWeapon.Greatsword > 0`, B1F field farming grants Hunter EXP + `GoldDrop` + mats (`101`/`102`), `hunterLevel >= 2`, crafted Tier-1 weapon (`1001`) + at least 2 Bone Armor parts (`2001..2008`).
     - **15m (`t = 900s`)**: `penLevel >= 4`, `dummyLevel >= 4`, `hunterLevel >= 3`, Bone 4-piece armor set active, solo B1F Boss (`101` Ash Wyvern) defeated within a healthy action-RPG TTK band (`15s..180s` estimated from player DPS vs `BaseHP = 4500`), boss `GoldDrop(450)` + `AshHorn(105)` + Accessory + `WyvernBossEgg(503)` carry -> place loop verified, and both monster & gear dismantle refund gold/materials while protecting deployed/equipped/locked entries.
     - **30m (`t = 1800s`)**: Repeated B1F Boss clears + hatched `WyvernBossEgg` deployed via `autoDeployBest`, `penLevel >= 5` (`PenFence_Lv3` or higher), `goldPerSec` grows substantially (`>= 10x` vs 5m), Ash Wyvern Armor crafted and Boss Accessories equipped, `LobbyBroadcastRules.buildBroadcasts` emits broadcasts for `gradeId >= LobbyDropBroadcastMinGrade (4)` (and skips `<= 3`), and every checkpoint profile passes `DataConfig.check(profile) == true` with finite positive metrics.

## 5. Edge Cases to Verify
1. **Legacy Tables Without `GoldDrop` or `PenPrefabName`**: `DungeonTableLoader.build` and `IdleSessionDomain.buildConfig` must continue working cleanly if synthetic unit test rows omit `GoldDrop` or `PenPrefabName` (falling back to `0` and `nil`).
2. **Invalid `GoldDrop` / `grantGold` Payloads**: `0`, negative numbers, `NaN`, and `math.huge` never corrupt `profile.gold` and never throw.
3. **Excel Serialization Sync**: `python scripts/sync_tables.py --check` and `python scripts/sync_localization.py --check` both pass with zero drift and zero missing keys.

## 6. Acceptance Criteria (Automated Tests Only)
- [x] `ConstDataSheet.xlsx`, `MonsterDataSheet.xlsx`, and `FacilityUpgradeDataSheet.xlsx` updated and synced via `scripts/sync-content.ps1 -TablesOnly`.
- [x] `DungeonTableLoader`, `FieldMobDomain`, `DungeonRuntimeDomain`, `IdleSessionDomain`, `IdleLoopAdapter`, and `DungeonRuntimeAdapter` wire `GoldDrop` cleanly with `--!strict` and pure-logic boundaries intact.
- [x] `tests/sim/Zone1EconomyBalance.spec.luau` passes all assertions (SSOT integrity, `GoldDrop` domain tests, 5m/15m/30m full-loop simulation).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
