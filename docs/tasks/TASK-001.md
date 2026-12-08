# TASK-001: M1 Idle Economy Core (BigNumber 10^200, 5-Grade Pen Hatch & Auto-Gold, Dummy Mastery)

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Status**: DONE
- **Pillar**: Idle / Infra (Milestone M1)

## 1. Goal
Implement the 100% pure-Luau core rules, player profile schema, and deterministic Lune unit + progression simulation tests for WildHunter's M1 Idle Loop:
1. 8-byte Luau `number` big-number safety & formatting up to $100^{100} = 10^{200}$ (`10T`, `10aa`, `10ab`, ...).
2. 5-Grade weighted egg hatching in the 1F Lobby Pen (click-to-claim into Pen or Inventory), automatic online/offline Gold generation (12h offline cap), and Pen Gold upgrades.
3. Training Dummy hits increasing per-weapon Mastery (`+N%` damage) and Dummy Gold upgrades.

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Rules/BigNumberRules.luau`
- `src/ReplicatedStorage/Shared/Rules/WeightedRollRules.luau`
- `src/ReplicatedStorage/Shared/Rules/PenIdleRules.luau`
- `src/ReplicatedStorage/Shared/Rules/MasteryRules.luau`
- `tests/unit/BigNumberRules.spec.luau`
- `tests/unit/PenIdleRules.spec.luau`
- `tests/unit/MasteryRules.spec.luau`
- `tests/sim/IdleProgression.spec.luau`

### Modify
- `src/ServerScriptService/Server/Core/DataConfig.luau` (upgrade `PlayerProfile` & `check` for M1 idle fields and 8-byte finite `0..1e250` Gold/Mastery)
- `tests/unit/AtlasLayoutRules.spec.luau` (update `DataConfig.check` test case if needed to match upgraded profile fields)

### Out of Scope (Do NOT touch)
- Roblox Adapters, RemoteEvents, Client UI, Lobby 3D plots, PVP toggle, Combat FSM (M2), Crafting/Armor/Accessories (M3), Dungeons/Bosses (M4).
- Do NOT edit `.xlsx` files or `scripts/sync_*.py`.

## 3. Reference (KDS & Existing Project Files)
- Golden pure-Luau pattern: `src/ReplicatedStorage/Shared/Rules/DamageRules.luau` & `tests/unit/DamageRules.spec.luau`.
- Existing CSV parser for loading M1 `.txt` tables in `tests/sim/`: `src/ReplicatedStorage/Core/CsvParser.luau`.
- Seeded M1 serialized tables under `src/ReplicatedStorage/Shared/Table/`:
  - `GradeDataSheet.txt`, `ConstDataSheet.txt`, `MonsterDataSheet.txt`, `EggDataSheet.txt`, `FacilityUpgradeDataSheet.txt`, `HunterLevelDataSheet.txt`.
- Optional KDS Gacha weighted roll reference (read only if needed): `D:\KDefenceSimulator\src\ReplicatedStorage\Shared\Gacha.luau` (see `docs/kds-index.md`).

## 4. Specification & Data Contracts

### 4.1 `BigNumberRules.luau`
```luau
export type BigNumberConfig = {
	maxCap: number?, -- default 1e250
}

BigNumberRules.MAX_CAP = 1e250
BigNumberRules.isFinite(value: any): boolean
BigNumberRules.clamp(value: number, maxCap: number?): number -- NaN/neg -> 0, > maxCap -> maxCap
BigNumberRules.add(a: number, b: number, maxCap: number?): number
BigNumberRules.sub(a: number, b: number): number -- clamps floor to 0
BigNumberRules.mul(a: number, b: number, maxCap: number?): number
BigNumberRules.format(value: number, decimals: number?): string
```
- **Formatting rules (`format`)**:
  - Negative / NaN -> `"0"`.
  - `< 1000` -> rounded integer string (e.g. `0`, `999`).
  - `1e3` -> `K`, `1e6` -> `M`, `1e9` -> `B`, `1e12` -> `T`.
  - `1e15` -> `aa`, `1e18` -> `ab`, ..., `1e90` -> `az`, `1e93` -> `ba`, ..., continuing base-26 two-letter suffixes covering well past `1e200` (`100^100`).
  - Default `decimals = 2`, trimming unnecessary trailing zeros (e.g. `10000` -> `"10K"`, `1250000` -> `"1.25M"`, `1e18` -> `"1ab"`, `10e18` -> `"10ab"`, `1e200` -> valid two-letter suffix without `inf`/`nan`).

### 4.2 `WeightedRollRules.luau`
```luau
export type WeightedEntry = {
	id: number,
	weight: number,
}

WeightedRollRules.parseWeightList(raw: string): { WeightedEntry }
WeightedRollRules.roll(entries: { WeightedEntry }, rng: () -> number): number
```
- Parses `"1:58;2:27;3:10;4:4;5:1"` into `{ WeightedEntry }`. Ignores empty segments; throws on non-positive weight or malformed token.
- `rng()` returns a deterministic float in `[0, 1)`. Clamp `r = math.clamp(rng(), 0, 0.999999999999)` so `r == 1` never returns `nil`.

### 4.3 `PenIdleRules.luau`
```luau
export type MonsterInstance = {
	uid: string,
	monsterId: number,
	gradeId: number, -- 1..5
}

export type IncubatingEgg = {
	uid: string,
	eggId: number,
	placedAt: number,
	hatchReadyAt: number,
}

export type PenState = {
	penLevel: number,
	gold: number,
	eggs: { IncubatingEgg },
	deployedMonsters: { MonsterInstance },
	inventoryMonsters: { MonsterInstance },
	lastGoldTickAt: number,
}

export type HatchDestination = "Pen" | "Inventory"

export type PenConfig = {
	maxEggQueue: number, -- 4
	offlineCapSeconds: number, -- 12 * 3600
	grades: { [number]: { penGoldMult: number, defaultRollWeight: number } },
	monsters: { [number]: { penGoldPerSec: number } },
	eggs: { [number]: { hatchSeconds: number, monsterWeights: { WeightedRollRules.WeightedEntry }, gradeWeights: { WeightedRollRules.WeightedEntry } } },
	penLevels: { [number]: { upgradeGoldCost: number, penSlots: number, penGoldMult: number, penHatchSpeedMult: number } },
}
```
Required pure functions (return `(ok: boolean, resultOrReason: any)` or typed result structs — never mutate caller tables unexpectedly, or document immutable/clone behavior clearly):
1. `PenIdleRules.placeEgg(state, config, eggId, eggUid, now)`
   - Reject if `#state.eggs >= config.maxEggQueue` (`"EggQueueFull"`) or unknown `eggId` (`"UnknownEgg"`).
   - Compute `effectiveHatchSec = egg.hatchSeconds / math.max(0.1, levelCfg.penHatchSpeedMult)`.
   - Appends `{ uid = eggUid, eggId = eggId, placedAt = now, hatchReadyAt = now + effectiveHatchSec }`.
2. `PenIdleRules.canHatch(egg, now): boolean` -> `now >= egg.hatchReadyAt`.
3. `PenIdleRules.hatchEgg(state, config, eggUid, destination, monsterUid, now, rng)`
   - Reject if egg not found (`"EggNotFound"`) or `now < egg.hatchReadyAt` (`"NotReady"`).
   - Roll `monsterId` via `egg.monsterWeights` and `gradeId` (`1..5`) via `egg.gradeWeights`.
   - Create `MonsterInstance = { uid = monsterUid, monsterId = monsterId, gradeId = gradeId }`.
   - If `destination == "Pen"` and `#state.deployedMonsters >= levelCfg.penSlots`: reject with `"PenFull"` (caller/UI can prompt user to pick `"Inventory"` or swap).
   - Remove egg from `state.eggs`, insert monster into `deployedMonsters` or `inventoryMonsters`, return hatched `MonsterInstance`.
4. `PenIdleRules.calculateGoldPerSec(state, config): number`
   - Sum over `deployedMonsters`: `monster.penGoldPerSec * grade.penGoldMult`, then multiply by `penLevelCfg.penGoldMult` and clamp via `BigNumberRules.clamp`.
5. `PenIdleRules.accrueGold(state, config, now, isOffline: boolean?): (PenState, number)`
   - `elapsed = math.max(0, now - state.lastGoldTickAt)`.
   - If `isOffline == true`, clamp `elapsed = math.min(elapsed, config.offlineCapSeconds)`.
   - `earned = BigNumberRules.mul(goldPerSec, elapsed)`.
   - Update `gold = BigNumberRules.add(state.gold, earned)` and `lastGoldTickAt = now`. Return `(nextState, earned)`.
6. `PenIdleRules.upgradePen(state, config)`
   - Look up `nextLevel = state.penLevel + 1` in `config.penLevels`.
   - Reject if max level (`"MaxLevel"`) or `state.gold < nextCfg.upgradeGoldCost` (`"InsufficientGold"`).
   - Deduct gold and increment `penLevel`.

### 4.4 `MasteryRules.luau`
```luau
export type WeaponType = "Greatsword" | "Hammer" | "DualBlades" | "Staff"

export type MasteryState = {
	dummyLevel: number,
	gold: number,
	masteryByWeapon: { [WeaponType]: number },
}

export type MasteryConfig = {
	damagePctPerPoint: number, -- 1.0 (+1% per point)
	dummyLevels: { [number]: { upgradeGoldCost: number, masteryPerHit: number } },
}
```
Required pure functions:
1. `MasteryRules.isValidWeaponType(weaponType: string): boolean`
2. `MasteryRules.applyDummyHit(state, config, weaponType: WeaponType, hitCount: number?): (boolean, MasteryState | string, number?)`
   - Adds `dummyCfg.masteryPerHit * math.max(1, math.floor(hitCount or 1))` to `masteryByWeapon[weaponType]` clamped via `BigNumberRules.MAX_CAP`.
3. `MasteryRules.getDamageMultiplier(masteryValue: number, damagePctPerPoint: number?): number`
   - Returns `1 + (BigNumberRules.clamp(masteryValue) * (damagePctPerPoint or 1.0) / 100)`.
4. `MasteryRules.upgradeDummy(state, config): (boolean, MasteryState | string)`
   - Reject `"MaxLevel"` or `"InsufficientGold"`; deduct gold and increment `dummyLevel`.

### 4.5 `DataConfig.luau` Schema Upgrade
Update `PlayerProfile` in `src/ServerScriptService/Server/Core/DataConfig.luau` to support M1 persistence while keeping `check` pure (zero Roblox globals):
- `schemaVersion = 1`
- `gold = 0` (finite `number`, `0 <= v <= 1e250` — do NOT use `v % 1 == 0` because 8-byte doubles up to `1e200` include large magnitudes and fractional intermediate values)
- `gems = 0` (non-negative int)
- `hunterLevel = 1`, `hunterExp = 0`
- `unlockedZoneId = 1`, `highestBossId = 0`
- `penLevel = 1`, `dummyLevel = 1`
- `weaponMastery = { Greatsword = 0, Hammer = 0, DualBlades = 0, Staff = 0 }` (each finite `0..1e250`)
- `penEggs = {}`, `penMonsters = {}`, `monsterInventory = {}`
- `lastActiveUnix = 0`

## 5. Edge Cases to Cover in Tests
1. `BigNumberRules`: `0`, `999`, `1000`, `1e12` (`1T`), `1e15` (`1aa`), `1e18` (`1ab`), `1e200` (`100^100`), `NaN`, `-100`, `math.huge` -> clamped to `1e250`, subtraction floor at `0`.
2. `PenIdleRules`:
   - Clicking egg 0.01s before `hatchReadyAt` fails with `"NotReady"`.
   - Clicking at exact `hatchReadyAt` succeeds; Grade 5 (`Mythic`) produces `20x` the Gold/sec of Grade 1 (`Common`).
   - Placing into `"Pen"` when full returns `"PenFull"`, while `"Inventory"` succeeds.
   - Offline accrual over 48 hours caps cleanly at 12 hours (`43200s`), whereas clock rollback (`now < lastGoldTickAt`) yields `0` gold (no negative gold exploit).
3. `MasteryRules`:
   - Separate mastery pools per weapon (`Greatsword` hit does not raise `Staff`).
   - High mastery (`1e100`) remains finite and scales `getDamageMultiplier` cleanly.
4. `tests/sim/IdleProgression.spec.luau`:
   - Reads real serialized M1 `.txt` sheets (`GradeDataSheet.txt`, `ConstDataSheet.txt`, `MonsterDataSheet.txt`, `EggDataSheet.txt`, `FacilityUpgradeDataSheet.txt`, `HunterLevelDataSheet.txt`) via `CsvParser`.
   - Verifies referential integrity (all `Egg.MonsterWeights` IDs exist in `MonsterDataSheet`, all `GradeId` exist in `GradeDataSheet`, all `Monster.EggDropId` exist in `EggDataSheet`).
   - Simulates player progression at `t = 2m, 10m, 30m, 12h (offline)` and verifies monotonic Gold growth, achievable first Pen/Dummy upgrade within early play, and zero `NaN`/`Inf`.

## 6. Acceptance Criteria (Automated Tests Only)
- [ ] All 4 pure rule modules + updated `DataConfig.luau` implemented with `--!strict` and zero Roblox engine globals.
- [ ] Unit specs (`BigNumberRules`, `PenIdleRules`, `MasteryRules`) + `tests/sim/IdleProgression.spec.luau` pass deterministically.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
