# TASK-008: M5-C1 Vertical Dungeon & Boss Runtime Domain + Table Loader

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Status**: DONE
- **Pillar**: BossAction / HackAndSlash (Milestone M5-C1 — Pure Server Dungeon & Boss Orchestration)

## 1. Goal (1-2 sentences)
Build the 100% pure Luau `DungeonTableLoader` and `DungeonRuntimeDomain` that wire `DungeonDataSheet`, `MonsterDataSheet`, `BossPartDataSheet`, `BossPatternDataSheet` into `DungeonSessionRules`, `BossCombatFSM`, and `TargetSelectionRules` so vertical B1F–B15F floor sessions, Boss Arena locking, 10s delayed HP scaling, 4-axis boss combat, and respawn routing are fully verified before thin Roblox adapters (`TASK-009`).

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau` (100% pure Luau `--!strict` loader for `ConstDataSheet`, `DungeonDataSheet`, `MonsterDataSheet`, `BossPartDataSheet`, `BossPatternDataSheet`)
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` (100% pure Luau `--!strict` floor & boss encounter orchestrator wrapping `DungeonSessionRules`, `BossCombatFSM`, `TargetSelectionRules`)
- `tests/unit/DungeonTableLoader.spec.luau`
- `tests/unit/DungeonRuntimeDomain.spec.luau`

### Out of Scope (Do NOT touch)
- Roblox Workspace whitebox spawning, RemoteEvents, or Client UI (`TASK-009` will wrap `DungeonRuntimeDomain` in `DungeonRuntimeAdapter` + Style 1 Floor Selector `ModalShell` & Boss 4-Axis HUD).
- `.xlsx` data sheets, `src/localization/WildHunter.csv`, `scripts/sync_*.py`, or existing M1–M4 pure rule modules (`DungeonSessionRules`, `BossCombatFSM`, `TargetSelectionRules`, `CombatActionFSM`).
- Existing `IdleHudController.client.luau` or `CombatController.client.luau`.

## 3. Mandatory Harness Rules
- **Pure Logic Boundary**: Both `DungeonTableLoader.luau` and `DungeonRuntimeDomain.luau` MUST be 100% pure Luau with `--!strict` (ZERO `game`, `workspace`, `Players`, `RunService`, `Instance`, `task`).
- **Dual Require Pattern**: Use the established `if script then ... else loadModule(...)` pattern (see `IdleSessionDomain.luau` / `BossCombatFSM.luau`) so modules run identically in Lune tests and Roblox Studio.
- **Immutability**: Every domain transition MUST return updated state without mutating caller input tables.

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau`
```luau
export type DungeonTablesInput = {
	consts: { { [string]: string } },
	dungeons: { { [string]: string } },
	monsters: { { [string]: string } },
	bossParts: { { [string]: string } },
	bossPatterns: { { [string]: string } },
}

export type MobSpawnEntry = {
	monsterId: number,
	count: number,
}

export type FloorConfig = {
	floor: number,
	nameKey: string,
	unlockHunterLv: number,
	originY: number,
	maxPlayers: number,
	mobPool: { MobSpawnEntry },
	mobRespawnSec: number,
	bossMonsterId: number,
	bossRespawnSec: number,
	hpMults: DungeonSessionRules.HpMultipliers, -- [1]=1, [2]=HpMult2P, [3]=HpMult3P, [4]=HpMult4P
}

export type MonsterConfig = {
	id: number,
	nameKey: string,
	isBoss: boolean,
	baseHp: number,
	baseDamage: number,
	hunterExp: number,
	stunThreshold: number,
	knockdownThreshold: number,
	eggDropId: number?,
	eggDropChance: number,
	prefabName: string,
}

export type LoadedDungeonData = {
	scaleDownDelaySec: number,
	dungeonSizeStuds: number,
	floorsByNumber: { [number]: FloorConfig },
	floorList: { FloorConfig }, -- sorted ascending by floor (1..15)
	monstersById: { [number]: MonsterConfig },
	bossPartsByMonsterId: { [number]: { BossCombatFSM.BossPartConfig } },
	bossPatternsByMonsterId: { [number]: { BossCombatFSM.BossPatternConfig } },
}
```
- `DungeonTableLoader.build(tables: DungeonTablesInput): LoadedDungeonData`
  - Reads `HpScaleDownDelaySec` (default `10`) and `DungeonSizeStuds` (default `500`) from `consts`.
  - Parses semicolon-delimited `MobPool` (e.g. `"1:10;2:6"`) safely, skipping malformed entries.
  - Parses `BossPartDataSheet` (`BreakPartId`, `HitZone`, `HitZoneMult`, `BreakThresholdRatio`, `BreakRewardItemId`, `BreakRewardCount`) grouped by `MonsterId`.
  - Parses `BossPatternDataSheet` (`Id`, `PatternCode`, `Weight`, `MinRange`, `MaxRange`, `TelegraphSec`, `HitStartSec`, `HitEndSec`, `RecoveryEndSec`, `DamageMult`, `TargetThreatWeight`, `TargetDistWeight`, `AnimClipName`) grouped by `MonsterId`.

### 4.2 `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau`
```luau
export type FloorRuntimeState = {
	floor: number,
	session: DungeonSessionRules.DungeonSessionState,
	boss: BossCombatFSM.BossState,
	bossTargetUserId: number?,
	bossRespawnAt: number?,
	threatByUserId: { [number]: number },
}

export type DungeonWorldState = {
	floors: { [number]: FloorRuntimeState },
	playerFloor: { [number]: number }, -- userId -> active floor
}

export type PlayerCandidateInput = {
	userId: number,
	distance: number,
	alive: boolean?,
}

export type BossHitCommand = {
	userId: number,
	damage: number,
	stunDamage: number,
	knockdownDamage: number,
	partBreakDamage: number,
	partId: string?,
}

export type BossHitOutcome = {
	accepted: boolean,
	reason: string?,
	nextWorld: DungeonWorldState,
	appliedHpDamage: number,
	triggeredStun: boolean,
	triggeredKnockdown: boolean,
	brokenPartId: string?,
	bonusDrop: BossCombatFSM.BonusDrop?,
	bossKilled: boolean,
	participantUserIds: { number }, -- populated on bossKilled for reward distribution
	hunterExpReward: number,        -- populated on bossKilled
}

export type FloorStepEvent = {
	floor: number,
	kind: "PatternStarted" | "BossHitStart" | "BossHitEnd" | "BossRespawned" | "BossReset",
	patternCode: string?,
	targetUserId: number?,
	damage: number?,
}
```
Required pure functions:
1. `DungeonRuntimeDomain.createWorld(data: DungeonTableLoader.LoadedDungeonData): DungeonWorldState`
   - Initializes `FloorRuntimeState` for every floor in `data.floorList` using `DungeonSessionRules.createSession` (with `bossBaseHp = bossMonster.baseHp`, `fieldMobBaseHp = 100` or first mob pool monster's `baseHp`) and `BossCombatFSM.createInitial(...)`.
2. `DungeonRuntimeDomain.enterFloor(world: DungeonWorldState, data: DungeonTableLoader.LoadedDungeonData, userId: number, floor: number, hunterLevel: number, now: number): (boolean, DungeonWorldState | string)`
   - Rejects unknown floor (`"InvalidFloor"`), insufficient `hunterLevel < floorCfg.unlockHunterLv` (`"HunterLevelTooLow"`), or already in a floor (`"AlreadyInDungeon"` unless same floor -> idempotent OK).
   - Delegates to `DungeonSessionRules.joinDungeon` (returns `"DungeonFull"` when 4 players already present).
3. `DungeonRuntimeDomain.leaveFloor(world: DungeonWorldState, data: DungeonTableLoader.LoadedDungeonData, userId: number, now: number): DungeonWorldState`
   - Removes player cleanly from dungeon, boss zone, and threat table; if the Boss Zone becomes empty while encounter was active, resets boss HP/phase/parts and unlocks barrier cleanly!
4. `DungeonRuntimeDomain.enterBossZone(world: DungeonWorldState, data: DungeonTableLoader.LoadedDungeonData, userId: number, now: number): (boolean, DungeonWorldState | string)`
   - Delegates to `DungeonSessionRules.enterBossZone` (rejects `"NotInDungeon"`, `"BarrierLocked"`).
   - If boss is alive (`boss.phase ~= "Dead"`) and encounter is not yet active, automatically triggers `DungeonSessionRules.startBossEncounter` (locking the Arena Collision Barrier for current boss-zone participants!).
   - Synchronizes `boss.maxHp` / `boss.hp` proportionally with `session.bossScaling.maxHp` whenever `bossScaling` changes!
5. `DungeonRuntimeDomain.leaveBossZone(world: DungeonWorldState, data: DungeonTableLoader.LoadedDungeonData, userId: number, now: number): (boolean, DungeonWorldState | string)`
   - Delegates to `DungeonSessionRules.leaveBossZone` (rejects `"BarrierLocked"` while encounter is active).
6. `DungeonRuntimeDomain.applyBossHit(world: DungeonWorldState, data: DungeonTableLoader.LoadedDungeonData, cmd: BossHitCommand, now: number): BossHitOutcome`
   - Rejects if player is not inside an active floor (`"NotInDungeon"`), not in `session.encounterParticipants` (`"NotBossParticipant"`), or boss is `"Dead"` (`"BossDead"`).
   - Applies `BossCombatFSM.applyHit(floor.boss, ..., partConfig)`, mirrors updated `hp` back to `session.bossScaling.currentHp`, adds `appliedHpDamage` to `threatByUserId[cmd.userId]`, and if `bossKilled`:
     - Sets `bossRespawnAt = now + floorCfg.bossRespawnSec`
     - Unlocks arena barrier (`barrierActive = false`, `bossEncounterActive = false`) and clears `encounterParticipants` while keeping players in the floor
     - Populates `participantUserIds` (sorted ascending for determinism) and `hunterExpReward = bossMonster.hunterExp`.
7. `DungeonRuntimeDomain.onPlayerDeath(world: DungeonWorldState, data: DungeonTableLoader.LoadedDungeonData, userId: number, now: number): (DungeonWorldState, DungeonSessionRules.RespawnDestination?)`
   - Delegates to `DungeonSessionRules.onPlayerDeath`: returns `"BossEntrance"` if player died inside Boss Zone, `"DungeonEntrance"` if outside Boss Zone, or `nil` if not in a dungeon.
   - If Boss Zone becomes empty after death (barrier deactivated), resets boss state to full scaled HP / `"Idle"` / fresh parts and clears `threatByUserId`.
8. `DungeonRuntimeDomain.stepFloor(world: DungeonWorldState, data: DungeonTableLoader.LoadedDungeonData, floor: number, now: number, dt: number, candidates: { PlayerCandidateInput }, rng: () -> number): (DungeonWorldState, { FloorStepEvent })`
   - Calls `DungeonSessionRules.tick(session, now, floorCfg.hpMults)` and syncs `boss.maxHp` / `boss.hp` ratio if 10s delayed scale-down fired!
   - If `boss.phase == "Dead"` and `bossRespawnAt ~= nil` and `now >= bossRespawnAt`: respawns boss fresh at current scaled HP and emits `"BossRespawned"`.
   - If `session.bossEncounterActive` and `boss.phase == "Idle"` and `#candidates > 0`:
     - Selects target via `TargetSelectionRules.selectTarget` (using `threatByUserId`) and picks pattern via `BossCombatFSM.choosePattern(patterns, targetDistance, rng)`, calls `BossCombatFSM.startPattern`, emits `"PatternStarted"`.
   - Steps `BossCombatFSM.step(boss, dt)` and translates `"HitStart"` / `"HitEnd"` into `FloorStepEvent`s (`"BossHitStart"` with `damage = bossMonster.baseDamage * pattern.damageMult`, `"BossHitEnd"`).

## 5. Edge Cases to Cover in Tests
1. `tests/unit/DungeonTableLoader.spec.luau`:
   - Loads real `ConstDataSheet.txt`, `DungeonDataSheet.txt` (15 floors B1F..B15F, `OriginY = -500 * Floor`), `MonsterDataSheet.txt`, `BossPartDataSheet.txt` (`Horn`/`Tail`/`Wing` for `AshWyvern` `101`), and `BossPatternDataSheet.txt` (4 patterns for `101`).
   - Verifies `hpMults` maps `[1]=1, [2]=1.7, [3]=2.4, [4]=3.2` and `MobPool` parses `1:10;2:6`.
2. `tests/unit/DungeonRuntimeDomain.spec.luau`:
   - Hunter level gate rejects `enterFloor` when `hunterLevel < unlockHunterLv`; 5th player rejected with `"DungeonFull"`.
   - Entering Boss Zone activates `barrierActive = true`; outsider trying `enterBossZone` rejected with `"BarrierLocked"`; participant trying `leaveBossZone` rejected with `"BarrierLocked"`.
   - Immediate HP scale-up on 2nd player joining boss zone (preserving HP ratio) + **10-second delayed scale-down** when player dies/leaves (no instant drop at `t + 9.9`, drops at `t + 10.0`).
   - All 4 damage channels work end-to-end (`Damage`, `Stun`, `Knockdown`, `PartBreak` yielding `Horn` bonus drop `ItemId=105`), threat accumulates, and killing boss sets `bossRespawnAt`, unlocks barrier, and respawns cleanly once `now >= bossRespawnAt`.
   - When last participant dies inside Boss Zone: returns `"BossEntrance"`, deactivates barrier, and resets boss to full HP / `"Idle"`.
   - `stepFloor` deterministically selects target + pattern (`"PatternStarted"`) and fires `"BossHitStart"` (with scaled damage) and `"BossHitEnd"` on exact pattern timestamps.
   - Immutability check: input `DungeonWorldState` is never mutated.

## 6. Acceptance Criteria (Automated Tests Only)
- [x] `DungeonTableLoader.luau` and `DungeonRuntimeDomain.luau` are 100% pure Luau with `--!strict` (zero Roblox globals).
- [x] `tests/unit/DungeonTableLoader.spec.luau` and `tests/unit/DungeonRuntimeDomain.spec.luau` cover every happy path and edge case above.
- [x] `rojo sourcemap default.project.json --output NUL` exits `0`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
