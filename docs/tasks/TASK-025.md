# TASK-025: Phase 1-B Dummy Auto-Train Rules & IdleSessionDomain Carry/Dismantle/Lock Wiring

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok4.7 High` *(100% pure Luau rules + domain integration + Lune tests with explicit contracts)*
- **Status**: DONE
- **Pillar**: Idle (Phase 1-B of `docs/ROADMAP_V1.md`)

## 1. Goal (1-2 sentences)
Implement `DummyAutoTrainRules` (5-stud circular zone auto-training FSM, mastery-per-second calculation, and Space-key exit to 5 studs right of the Training Dummy) and wire `CageCarryRules`, `DismantleRules`, monster locking, and `DummyAutoTrainRules` into `IdleSessionDomain` with full Lune unit coverage.

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Rules/DummyAutoTrainRules.luau`
  - 100% pure Luau `--!strict` module handling 5-stud circular entry detection around the owner's Training Dummy, auto-attack swing cadence & hit tick emission, live mastery-per-second rate computation, and Space-key immediate exit to 5 studs to the right of the dummy with brief re-entry cooldown protection.
- `tests/unit/DummyAutoAndIdleCarryDomain.spec.luau`
  - Lune unit tests covering `DummyAutoTrainRules` (zone entry/exit boundary, right-vector math for rotated plots, Space exit position & cooldown, auto-hit tick accumulation, mastery/sec rate, NaN/invalid inputs) and all new `IdleSessionDomain` transitions (carry start, place carried cage in Pen, store carried cage in inventory, place stored cage in Pen, monster lock toggle, single/batch monster dismantle + Gold accrual, Dungeon/PVP entry block checks, and `IdleSnapshot` v4 fields).

### Modify
- `src/ServerScriptService/Server/Domain/IdleSessionDomain.luau`
  - Extend `IdleConfig` with optional-const-backed defaults (`cageInventoryMaxSlots = 20`, `monsterDismantleGoldSec = 120`, `dummyAutoRadiusStuds = 5`, `dummyExitOffsetRightStuds = 5`, `dummyAutoAttackIntervalSec = 0.85`).
  - Wire `CageCarryRules`, `DismantleRules`, and `DummyAutoTrainRules` into `IdleSessionDomain` methods and extend `IdleSnapshot` with `carryingCage`, `cageInventory`, `cageInventoryMaxSlots`, `entryBlockReason`, and `dummyMasteryPerSec`.

### Out of Scope (Do NOT touch)
- `DataConfig.luau`, `CageCarryRules.luau`, `DismantleRules.luau`, `PenIdleRules.luau`, `MasteryRules.luau`, `LobbyLayoutRules.luau`.
- Server/Client Adapters (`IdleLoopAdapter`, `LobbyWhiteboxAdapter`, `DungeonRuntimeAdapter`, `IdleHudController`, etc. — handled in `TASK-026`).
- Excel `.xlsx` files, `WildHunter.csv`, `RemoteNames.luau`.

## 3. Architecture & Safety Constraints
- **Pure Logic Boundary**: Every created/modified file MUST remain 100% pure Luau with `--!strict` (ZERO `game`, `workspace`, `Players`, `RunService`, `Instance`, `task`, `typeof`).
- **Immutability**: No rule or domain method may mutate caller-provided tables.
- **Backward-Compatible Table Parsing**: `IdleSessionDomain.buildConfig(tables)` MUST read the new V1 `ConstDataSheet` keys via `constNumber(...)` with fallback defaults so existing `.txt` tables (before Phase 2 Excel updates) continue passing all existing tests without error.
- **Dual-Require Compatibility**: Follow the established `if script then require(...) else loadModule(...)` pattern.

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Rules/DummyAutoTrainRules.luau`
```luau
export type Vec3 = { x: number, y: number, z: number }
export type Vec2 = { x: number, z: number }

export type DummyAutoConfig = {
	autoRadiusStuds: number,         -- default 5
	exitOffsetRightStuds: number,    -- default 5
	attackIntervalSec: number,       -- default 0.85
	reentryCooldownSec: number,      -- default 0.60
}

export type DummyAutoState = {
	isTraining: boolean,
	attackTimerSec: number,
	cooldownUntilSec: number,
	hitsTriggered: number,
}

export type StepResult = {
	state: DummyAutoState,
	entered: boolean,
	hitCount: number,
}

export type ExitResult = {
	state: DummyAutoState,
	exited: boolean,
	exitPosition: Vec3?,
}

local DummyAutoTrainRules = {}

function DummyAutoTrainRules.defaultConfig(): DummyAutoConfig
function DummyAutoTrainRules.createState(): DummyAutoState
function DummyAutoTrainRules.isInsideZone(playerPos: Vec3, dummyPos: Vec3, radiusStuds: number): boolean
function DummyAutoTrainRules.computeRightVector(dummyFacing: Vec2): Vec2
function DummyAutoTrainRules.computeExitPosition(dummyPos: Vec3, dummyFacing: Vec2, offsetRightStuds: number): Vec3
function DummyAutoTrainRules.computeMasteryPerSec(masteryPerHit: number, attackIntervalSec: number): number
function DummyAutoTrainRules.step(
	state: DummyAutoState,
	playerPos: Vec3,
	dummyPos: Vec3,
	dt: number,
	nowSec: number,
	config: DummyAutoConfig
): StepResult
function DummyAutoTrainRules.exitByJump(
	state: DummyAutoState,
	dummyPos: Vec3,
	dummyFacing: Vec2,
	nowSec: number,
	config: DummyAutoConfig
): ExitResult
```
- **Rules & Edge Cases**:
  1. `isInsideZone`: uses horizontal XZ distance (`dx*dx + dz*dz`). Returns `true` strictly when `dist < radiusStuds` (strict `<` so standing exactly at `5.0` studs after exit never immediately re-triggers). Rejects `NaN`/`Inf` coordinates or non-positive radius (`false`).
  2. `computeRightVector(dummyFacing)`: in Roblox right-handed Y-up coordinates, `Right = Forward × Up = (-fz, fx)` normalized to unit length. If `dummyFacing` has near-zero length (`<= 1e-6`), fallback to `{ x = 1, z = 0 }`.
  3. `computeExitPosition(dummyPos, dummyFacing, offsetRightStuds)`: returns `{ x = dummyPos.x + right.x * offset, y = dummyPos.y, z = dummyPos.z + right.z * offset }` (for `dummyFacing = (0, -1)` and `offset = 5`, returns `(dummyPos.x + 5, dummyPos.y, dummyPos.z)`).
  4. `computeMasteryPerSec(masteryPerHit, attackIntervalSec)`: returns `masteryPerHit / attackIntervalSec` (returns `0` if inputs are `<= 0`, `NaN`, or `Inf`).
  5. `step(...)`:
     - Clamps invalid/negative `dt` to `0`.
     - If not training: if `nowSec >= state.cooldownUntilSec` and `isInsideZone(playerPos, dummyPos, config.autoRadiusStuds)`, sets `isTraining = true`, `entered = true`, `attackTimerSec = 0`.
     - If training: if player moved outside `autoRadiusStuds`, stops training (`isTraining = false`, `attackTimerSec = 0`, `hitCount = 0`). Otherwise advances `attackTimerSec += dt`, emits `hitCount = math.floor(attackTimerSec / interval)` (preserving remainder), and increments `hitsTriggered += hitCount`.
  6. `exitByJump(...)`:
     - If `not state.isTraining`, returns `{ state = cloned, exited = false, exitPosition = nil }`.
     - If `state.isTraining`, sets `isTraining = false`, `attackTimerSec = 0`, `cooldownUntilSec = nowSec + config.reentryCooldownSec`, and returns `{ state = nextState, exited = true, exitPosition = computeExitPosition(...) }`.

### 4.2 `src/ServerScriptService/Server/Domain/IdleSessionDomain.luau`
Add to `IdleConfig`:
```luau
export type IdleConfig = {
	pen: PenIdleRules.PenConfig,
	mastery: MasteryRules.MasteryConfig,
	starterEggId: number,
	cageInventoryMaxSlots: number,
	monsterDismantleGoldSec: number,
	dummyAuto: DummyAutoTrainRules.DummyAutoConfig,
}
```
Add to `IdleSnapshot` (keep all existing fields unchanged):
```luau
	carryingCage: DataConfig.ProfileCarriedCage?,
	cageInventory: { DataConfig.ProfileStoredCage },
	cageInventoryMaxSlots: number,
	entryBlockReason: CageCarryRules.EntryBlockReason?,
	dummyMasteryPerSec: number,
```
Add methods to `IdleSessionDomain`:
```luau
function IdleSessionDomain.canEnterDungeon(profile: DataConfig.PlayerProfile, config: IdleConfig): (boolean, CageCarryRules.EntryBlockReason?)
function IdleSessionDomain.canEnablePvp(profile: DataConfig.PlayerProfile, config: IdleConfig): (boolean, CageCarryRules.EntryBlockReason?)
function IdleSessionDomain.startCarryCage(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	uid: string,
	eggId: number,
	acquiredAt: number,
	sourceFloor: number
): (boolean, DataConfig.PlayerProfile | string)
function IdleSessionDomain.placeCarriedCageInPen(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	now: number
): (boolean, DataConfig.PlayerProfile | string)
function IdleSessionDomain.storeCarriedCageInInventory(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig
): (boolean, DataConfig.PlayerProfile | string)
function IdleSessionDomain.placeStoredCageInPen(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	cageUid: string,
	now: number
): (boolean, DataConfig.PlayerProfile | string)
function IdleSessionDomain.setMonsterLocked(
	profile: DataConfig.PlayerProfile,
	monsterUid: string,
	locked: boolean
): (boolean, DataConfig.PlayerProfile | string)
function IdleSessionDomain.dismantleMonsters(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	targetUids: { string }
): (boolean, DataConfig.PlayerProfile | string, DismantleRules.MonsterDismantleResult?)
function IdleSessionDomain.dismantleMonstersByMaxGrade(
	profile: DataConfig.PlayerProfile,
	config: IdleConfig,
	maxGradeId: number
): (boolean, DataConfig.PlayerProfile | string, DismantleRules.MonsterDismantleResult?)
```
- **Rules & Edge Cases**:
  1. `startCarryCage`: validates `config.pen.eggs[eggId] ~= nil` (returns `false, "UnknownEgg"` otherwise), delegates to `CageCarryRules.startCarry`, stores `nextProfile.carryingCage = carried`.
  2. `placeCarriedCageInPen`: requires `profile.carryingCage ~= nil` (`"NoCarriedCage"`), places into `penEggs` via `PenIdleRules.placeEgg` using `carried.eggId` and `carried.uid`, and clears `nextProfile.carryingCage = nil` ONLY if `PenIdleRules.placeEgg` succeeds (if Pen queue is full, `carryingCage` remains intact).
  3. `storeCarriedCageInInventory`: delegates to `CageCarryRules.storeCarriedCage`, clears `nextProfile.carryingCage = nil` and sets `nextProfile.cageInventory = nextInv` on success.
  4. `placeStoredCageInPen`: takes cage via `CageCarryRules.takeStoredCage`, places into Pen via `PenIdleRules.placeEgg`, and updates both `penEggs` and `cageInventory` ONLY if Pen placement succeeds (atomic rollback if Pen queue is full!).
  5. `setMonsterLocked`: searches both `penMonsters` and `monsterInventory`; updates `locked` flag (`true` / `false`) on the matching monster or returns `false, "MonsterNotFound"`.
  6. `dismantleMonsters` & `dismantleMonstersByMaxGrade`: builds `MonsterDismantleConfig` from `config.pen` + `config.monsterDismantleGoldSec`, invokes `DismantleRules`, replaces `nextProfile.monsterInventory = result.remainingInventory`, adds `result.goldGained` via `BigNumberRules.add` (never mutating input profile).
  7. `buildSnapshot`: populates `carryingCage`, `cageInventory`, `cageInventoryMaxSlots`, `entryBlockReason = CageCarryRules.getEntryBlockReason(...)`, and `dummyMasteryPerSec = DummyAutoTrainRules.computeMasteryPerSec(dummyLevelCfg.masteryPerHit, config.dummyAuto.attackIntervalSec)`.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/DummyAutoAndIdleCarryDomain.spec.luau` passes all assertions:
  - `DummyAutoTrainRules`: strict `< 5` stud entry, exit at exactly 5 studs right across multiple plot angles (`0°`, `90°`, `180°`, `270°`), re-entry cooldown prevents immediate re-trigger, multi-tick `dt` hit count & remainder, `computeMasteryPerSec`, invalid/NaN input safety.
  - `IdleSessionDomain`: `startCarryCage` blocks Dungeon & PVP, `placeCarriedCageInPen` atomically moves cage and clears carry (or keeps carry if Pen queue full), `storeCarriedCageInInventory` moves cage & triggers `CageInventoryFull` block at max slots, `placeStoredCageInPen` rolls back atomically if Pen queue is full, `setMonsterLocked` protects from both single & batch dismantle, `dismantleMonsters` / `dismantleMonstersByMaxGrade` award exact Gold and protect deployed monsters, `buildSnapshot` reports accurate `dummyMasteryPerSec` and `entryBlockReason`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + Excel/Localization checks + all `lune` tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.
