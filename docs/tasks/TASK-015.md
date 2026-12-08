# TASK-015: M5-F1 Pure Pen Monster Roster Management & 1F Lobby Opt-in PVP Duel Rules

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Status**: DONE
- **Pillar**: Idle / BossAction (Milestone M5-F1 — Pure Pen Roster Deploy/Recall/Swap/AutoBest/Release + 1F Lobby Opt-in PVP Duel Rules)

## 1. Goal (1-2 sentences)
Close the Pillar 1 Idle Progression loop by adding pure Luau Pen monster management (`deployMonster`, `recallMonster`, `swapMonster`, `autoDeployBest`, `releaseMonster`) in `PenIdleRules` & `IdleSessionDomain` (exposing `inventoryMonsters` in `IdleSnapshot`), and establish deterministic 1F Lobby Opt-in PVP duel validation/damage capping in a new pure `LobbyPvpRules` module with full Lune test coverage.

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Rules/LobbyPvpRules.luau` — 100% pure Luau 1F Lobby opt-in PVP duel eligibility, range/i-frame/spawn-protection checks, and anti-oneshot PVP damage capping.
- `tests/unit/LobbyPvpRules.spec.luau` — deterministic unit tests for `LobbyPvpRules`.

### Modify
- `src/ReplicatedStorage/Shared/Rules/PenIdleRules.luau` — add `getMonsterGoldPerSec`, `deployMonster`, `recallMonster`, `swapMonster`, `autoDeployBest`, and `releaseMonster` (100% pure & immutable).
- `src/ServerScriptService/Server/Domain/IdleSessionDomain.luau` — wire the 5 roster transitions and expose `inventoryMonsters: { DataConfig.ProfileMonster }` on `IdleSnapshot` (keeping `inventoryCount` for backward compatibility).
- `tests/unit/PenIdleRules.spec.luau` — add unit tests for all 6 new `PenIdleRules` functions and edge cases.
- `tests/unit/IdleSessionDomain.spec.luau` — add domain immutability, `DataConfig.check`, and snapshot `inventoryMonsters` tests for the 5 roster transitions.

### Out of Scope (Do NOT touch)
- Server runtime adapters (`IdleLoopAdapter`, `CombatRuntimeAdapter`, `DungeonRuntimeAdapter`, `EquipmentRuntimeAdapter`, `ServerBootstrap`).
- Client controllers, HUDs, `ResponsiveUiRules`, `WildHunter.csv`, `.xlsx` data sheets, or `DataConfig.luau` schema (schema v2 already stores `penMonsters` and `monsterInventory`).

## 3. Architecture & Pure-Logic Constraints
- Every created/modified source file MUST begin with `--!strict`.
- **Zero Roblox engine globals** (`game`, `workspace`, `RunService`, `Players`, `Instance`, `Vector3`, `CFrame`, `os.clock`, etc.) in `PenIdleRules`, `LobbyPvpRules`, and `IdleSessionDomain`.
- **Strict Immutability**: Never mutate caller-supplied `PenState`, `PlayerProfile`, or nested monster arrays; always return cloned tables.
- **No Schema Break**: Every profile returned by `IdleSessionDomain.*` MUST pass `DataConfig.check(profile) == true`.

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Rules/PenIdleRules.luau` (Additions)
Keep all existing types and functions unchanged. Add the following exported functions:

```luau
-- Per-monster gold/sec contribution.
-- If penLevel is omitted (nil): returns BigNumberRules.clamp(monsterCfg.penGoldPerSec * gradeCfg.penGoldMult).
-- If penLevel is provided: also multiplies by config.penLevels[penLevel].penGoldMult (or 0 if level unknown).
-- Returns 0 if monsterId or gradeId is unknown in config.
function PenIdleRules.getMonsterGoldPerSec(
	monster: MonsterInstance,
	config: PenConfig,
	penLevel: number?
): number

-- Moves an inventory monster into deployedMonsters if a pen slot is open.
-- Failure reasons: "InvalidUid" | "UnknownPenLevel" | "AlreadyDeployed" | "MonsterNotFound" | "PenFull"
function PenIdleRules.deployMonster(
	state: PenState,
	config: PenConfig,
	monsterUid: string
): (boolean, PenState | string)

-- Moves a deployed monster back into inventoryMonsters.
-- Failure reasons: "InvalidUid" | "NotDeployed" | "MonsterNotFound"
function PenIdleRules.recallMonster(
	state: PenState,
	monsterUid: string
): (boolean, PenState | string)

-- Swaps one deployed monster with one inventory monster in-place (preserving both indices).
-- Failure reasons: "InvalidUid" | "SameMonster" | "MonsterNotFound"
function PenIdleRules.swapMonster(
	state: PenState,
	deployedUid: string,
	inventoryUid: string
): (boolean, PenState | string)

-- Re-optimizes deployedMonsters + inventoryMonsters to maximize Gold/sec across available penSlots.
-- Deterministic sort key across all owned monsters:
--   1. getMonsterGoldPerSec(m, config) DESC
--   2. m.gradeId DESC
--   3. m.monsterId DESC
--   4. m.uid ASC
-- Returns (true, nextState, changed):
--   - changed = false if the exact set of deployed UIDs is already optimal (in this case return an untouched clone of state so UI order does not jitter).
--   - changed = true when the deployed UID set changes, placing the top min(penSlots, #all) in deployedMonsters and the rest in inventoryMonsters.
-- Failure reasons: (false, "UnknownPenLevel", false)
function PenIdleRules.autoDeployBest(
	state: PenState,
	config: PenConfig
): (boolean, PenState | string, boolean)

-- Permanently releases (deletes) a monster from inventoryMonsters ONLY.
-- Deployed monsters cannot be released directly (prevents accidental deletion of active earners).
-- Failure reasons: "InvalidUid" | "MonsterDeployed" | "MonsterNotFound"
function PenIdleRules.releaseMonster(
	state: PenState,
	monsterUid: string
): (boolean, PenState | string, MonsterInstance?)
```

Validation details:
- `"InvalidUid"` applies whenever `type(uid) ~= "string" or uid == ""`.
- `deployMonster` checks `UnknownPenLevel` after `InvalidUid`, then checks if `monsterUid` is in `inventoryMonsters` (if not, returns `"AlreadyDeployed"` when present in `deployedMonsters`, else `"MonsterNotFound"`), then checks `#state.deployedMonsters >= levelCfg.penSlots` (`"PenFull"`).
- `recallMonster` checks `InvalidUid`, then searches `deployedMonsters`; if absent, returns `"NotDeployed"` when present in `inventoryMonsters`, else `"MonsterNotFound"`.
- `releaseMonster` checks `InvalidUid`, returns `(false, "MonsterDeployed", nil)` when present in `deployedMonsters`, returns `(false, "MonsterNotFound", nil)` when absent from `inventoryMonsters`, else removes it and returns `(true, nextState, removedCopy)`.

### 4.2 `src/ServerScriptService/Server/Domain/IdleSessionDomain.luau` (Additions)
1. Extend `IdleSnapshot` with:
   ```luau
   inventoryMonsters: { DataConfig.ProfileMonster },
   ```
   Populate `inventoryMonsters = copyMonsters(profile.monsterInventory)` inside `IdleSessionDomain.buildSnapshot(...)` while preserving `inventoryCount = #profile.monsterInventory`.
2. Export pure domain wrappers (each delegates to `PenIdleRules`, applies via `applyPen`, and never mutates `profile`):
   ```luau
   function IdleSessionDomain.deployMonster(
   	profile: DataConfig.PlayerProfile,
   	config: IdleConfig,
   	monsterUid: string
   ): (boolean, DataConfig.PlayerProfile | string)

   function IdleSessionDomain.recallMonster(
   	profile: DataConfig.PlayerProfile,
   	monsterUid: string
   ): (boolean, DataConfig.PlayerProfile | string)

   function IdleSessionDomain.swapMonster(
   	profile: DataConfig.PlayerProfile,
   	deployedUid: string,
   	inventoryUid: string
   ): (boolean, DataConfig.PlayerProfile | string)

   function IdleSessionDomain.autoDeployBest(
   	profile: DataConfig.PlayerProfile,
   	config: IdleConfig
   ): (boolean, DataConfig.PlayerProfile | string, boolean)

   function IdleSessionDomain.releaseMonster(
   	profile: DataConfig.PlayerProfile,
   	monsterUid: string
   ): (boolean, DataConfig.PlayerProfile | string, PenIdleRules.MonsterInstance?)
   ```

### 4.3 `src/ReplicatedStorage/Shared/Rules/LobbyPvpRules.luau` (New Pure Module)
Models GDD Section 6.1 (1F Lobby Opt-in PVP Zone) with anti-oneshot scaling so big-number Mastery progression does not break duel gameplay:

```luau
export type PvpConfig = {
	damageScale: number, -- Default 0.35
	maxHpFractionPerHit: number, -- Default 0.45 (clamped to [0.05, 1.0]; guarantees >= 3 hits to defeat)
	spawnProtectionSec: number, -- Default 3.0
	duelRangeGraceStuds: number, -- Default 4.0
}

export type PvpParticipant = {
	userId: number,
	inLobby: boolean,
	pvpEnabled: boolean,
	alive: boolean,
	pos: { x: number, z: number },
	maxHp: number,
	currentHp: number,
	hasIFrame: boolean?,
	spawnProtectedUntil: number?,
}

export type PvpHitInput = {
	attacker: PvpParticipant,
	defender: PvpParticipant,
	rawDamage: number,
	isCritical: boolean?,
	weaponRangeStuds: number,
	now: number,
}

export type PvpHitResult = {
	accepted: boolean,
	reason: string?,
	evaded: boolean,
	damage: number,
	isCritical: boolean,
	defenderNextHp: number,
	defenderDefeated: boolean,
}

LobbyPvpRules.DEFAULT_CONFIG = {
	damageScale = 0.35,
	maxHpFractionPerHit = 0.45,
	spawnProtectionSec = 3.0,
	duelRangeGraceStuds = 4.0,
}

function LobbyPvpRules.canDuel(attacker: PvpParticipant, defender: PvpParticipant): (boolean, string?)
function LobbyPvpRules.isSpawnProtected(participant: PvpParticipant, now: number): boolean
function LobbyPvpRules.resolveHit(input: PvpHitInput, config: PvpConfig?): PvpHitResult
```

Deterministic evaluation order in `LobbyPvpRules`:
1. **`canDuel(attacker, defender)`**:
   - `attacker.userId == defender.userId` -> `false, "SamePlayer"`
   - `not attacker.inLobby or not defender.inLobby` -> `false, "NotInLobby"`
   - `not attacker.pvpEnabled` -> `false, "AttackerPvpOff"`
   - `not defender.pvpEnabled` -> `false, "DefenderPvpOff"`
   - `not attacker.alive or not isFinitePositive(attacker.currentHp)` -> `false, "AttackerDead"`
   - `not defender.alive or not isFinitePositive(defender.currentHp)` -> `false, "DefenderDead"`
   - Otherwise -> `true, nil`
2. **`isSpawnProtected(participant, now)`**:
   - Returns `false` if `now` is not finite or `participant.spawnProtectedUntil` is nil/non-finite.
   - Returns `now < participant.spawnProtectedUntil`.
3. **`resolveHit(input, config?)`**:
   - Validate all numeric inputs (`attacker.userId`, `defender.userId`, `pos.x`, `pos.z`, `maxHp`, `currentHp`, `rawDamage`, `weaponRangeStuds`, `now`) are finite numbers (`x == x and x > -math.huge and x < math.huge`), `defender.maxHp > 0`, `weaponRangeStuds >= 0`, `rawDamage >= 0`. If any check fails -> return `{ accepted = false, reason = "InvalidInput", evaded = false, damage = 0, isCritical = false, defenderNextHp = safeHp, defenderDefeated = false }`.
   - Call `canDuel(attacker, defender)`. If false -> return rejected result with that `reason` and `defenderNextHp = defender.currentHp`.
   - Horizontal distance check: `maxRange = weaponRangeStuds + math.max(0, cfg.duelRangeGraceStuds)`. If `dx*dx + dz*dz > maxRange*maxRange` -> rejected with `reason = "OutOfRange"`.
   - Spawn protection check: if `isSpawnProtected(defender, input.now)` -> rejected with `reason = "SpawnProtected"`.
   - Dodge i-frame check: if `defender.hasIFrame == true` -> return `{ accepted = true, reason = "Evaded", evaded = true, damage = 0, isCritical = false, defenderNextHp = defender.currentHp, defenderDefeated = false }`.
   - Damage calculation:
     - `scaled = input.rawDamage * math.max(0, cfg.damageScale)`
     - `capFraction = math.clamp(cfg.maxHpFractionPerHit, 0.05, 1.0)`
     - `hitCap = math.max(1, math.floor(defender.maxHp * capFraction + 0.5))`
     - `damage = if scaled > 0 then math.min(hitCap, math.max(1, math.floor(scaled + 0.5))) else 0`
     - `defenderNextHp = math.max(0, defender.currentHp - damage)`
     - `defenderDefeated = defenderNextHp <= 0`
     - Return `{ accepted = true, reason = nil, evaded = false, damage = damage, isCritical = input.isCritical == true, defenderNextHp = defenderNextHp, defenderDefeated = defenderDefeated }`.

## 5. Edge Cases to Cover in Tests
1. `tests/unit/PenIdleRules.spec.luau`:
   - `getMonsterGoldPerSec` with and without `penLevel`, unknown `monsterId` / `gradeId` returning `0`, and Mythic (20x) vs Common comparison.
   - `deployMonster`: happy path, `"InvalidUid"`, `"AlreadyDeployed"`, `"MonsterNotFound"`, `"PenFull"`, `"UnknownPenLevel"`, and input state immutability.
   - `recallMonster`: happy path, `"InvalidUid"`, `"NotDeployed"`, `"MonsterNotFound"`, and gold/sec dropping after recall.
   - `swapMonster`: happy path preserves exact array indices in both `deployedMonsters` and `inventoryMonsters`; rejects `"InvalidUid"`, `"SameMonster"`, and `"MonsterNotFound"`.
   - `autoDeployBest`: promotes Mythic/Epic inventory monsters over Common deployed ones (`changed == true`), fills empty slots when under capacity, deterministic tie-breaking (`goldPerSec` -> `gradeId` -> `monsterId` -> `uid`), and second consecutive call returns `changed == false` without altering deployed order.
   - `releaseMonster`: deletes from `inventoryMonsters` and returns removed instance; rejects `"MonsterDeployed"` when trying to release a deployed monster, `"InvalidUid"`, and `"MonsterNotFound"`.
2. `tests/unit/IdleSessionDomain.spec.luau`:
   - Full roster lifecycle on real M1 sheets (`hatchEgg` overflow -> `inventoryMonsters` present in `buildSnapshot` -> `deployMonster` after `upgradePen` -> `swapMonster` -> `recallMonster` -> `autoDeployBest` -> `releaseMonster`), asserting input profile immutability and `DataConfig.check(nextProfile) == true` at every step.
3. `tests/unit/LobbyPvpRules.spec.luau`:
   - `canDuel` rejects `"SamePlayer"`, `"NotInLobby"` (attacker or defender in dungeon), `"AttackerPvpOff"`, `"DefenderPvpOff"`, `"AttackerDead"`, `"DefenderDead"`.
   - `resolveHit` rejects `NaN` / `math.huge` / negative `rawDamage` or `weaponRangeStuds` (`"InvalidInput"`), out-of-range attacks (`"OutOfRange"`), and spawn-protected targets (`"SpawnProtected"`, expiring cleanly at exact `now == spawnProtectedUntil`).
   - Dodge i-frames return `accepted = true, evaded = true, damage = 0, defenderNextHp == defender.currentHp`.
   - Anti-oneshot cap: an endgame `1e20` Mastery hit against a `1000 HP` player caps strictly at `450` (`45%`), requiring 3 hits (`1000 -> 550 -> 100 -> 0`) with `defenderDefeated = true` on the lethal hit.

## 6. Acceptance Criteria (Automated Tests Only)
- [x] `PenIdleRules.luau`, `IdleSessionDomain.luau`, and `LobbyPvpRules.luau` are 100% pure Luau with `--!strict` (zero Roblox globals).
- [x] `IdleSnapshot` exposes `inventoryMonsters` while keeping `inventoryCount` intact.
- [x] `tests/unit/PenIdleRules.spec.luau`, `tests/unit/IdleSessionDomain.spec.luau`, and `tests/unit/LobbyPvpRules.spec.luau` pass all new and existing cases.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
