# TASK-010: M5-D1 Pure Field Mob Swarm Domain & Compact Binary MobMotionCodec

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Status**: TODO
- **Pillar**: HackAndSlash (Milestone M5-D1 — Pure Field Mob Swarm, AoE Cleave, Drops & Compact Motion Codec)

## 1. Goal (1-2 sentences)
Build the 100% pure Luau `MobMotionCodec` (compact 24-byte binary snapshot adapted from KDS `UnitMotionCodec`) and `FieldMobDomain` (floor `MobPool` spawning, party HP scaling, weighted chase + separation steering, Diablo-style multi-target AoE cleave, respawns, and Egg/Material/EXP drop rolls) so the B1F–B15F Hack-and-Slash field loop is fully verified in Lune before wiring thin Roblox adapters (`TASK-011`).

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Util/MobMotionCodec.luau` (100% pure Luau `--!strict` binary `buffer` encoder/decoder for compact mob swarm replication)
- `src/ServerScriptService/Server/Domain/FieldMobDomain.luau` (100% pure Luau `--!strict` floor mob swarm simulation, party HP scaling, AoE cleave hit resolution, and loot/egg drop roller)
- `tests/unit/MobMotionCodec.spec.luau`
- `tests/unit/FieldMobDomain.spec.luau`

### Modify
- `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau` — parse `MatDrops` (`"ItemId:Min-Max:Chance;..."`) from `MonsterDataSheet` into `MonsterConfig.matDrops` (backward-compatible).
- `tests/unit/DungeonTableLoader.spec.luau` — assert `matDrops` parsing on real `MonsterDataSheet.txt` rows and malformed fallback inputs.

### Out of Scope (Do NOT touch)
- Roblox Workspace mob model spawning, `UnreliableRemoteEvent` networking, client interpolation renderer, or `CombatRuntimeAdapter` / `CombatController` `HitMobs` glue (`TASK-011` will wire `FieldMobDomain` + `MobMotionCodec` into Roblox).
- `.xlsx` data sheets, `src/localization/WildHunter.csv`, `scripts/sync_*.py`, or existing M1–M4 / M5-C rules (`DungeonRuntimeDomain`, `DungeonLayoutRules`, `BossCombatFSM`, `DungeonSessionRules`, `ResponsiveUiRules`).

## 3. Reference (KDS Pinpoint Reuse)
- From `docs/kds-index.md`: `D:\KDefenceSimulator\src\ReplicatedStorage\Shared\Util\UnitMotionCodec.luau` — port the compact binary `buffer` header + fixed-stride entry + centi-degree `i16` angle packing pattern, stripped of `CFrame`/`game` dependencies so `MobMotionCodec.luau` is 100% pure Luau and runs identically in Lune and Roblox.

## 4. Mandatory Harness Rules
- **Pure Logic Boundary**: `MobMotionCodec.luau`, `FieldMobDomain.luau`, and `DungeonTableLoader.luau` MUST be 100% pure Luau with `--!strict` (ZERO `game`, `workspace`, `Players`, `RunService`, `Instance`, `task`, `CFrame`, `Vector3`).
- **Dual Require Pattern**: Use the established `if script then ... else loadModule(...)` pattern inside `FieldMobDomain.luau` so it runs identically in Lune tests and Roblox Studio.
- **Immutability**: Every `FieldMobDomain` function MUST return updated state without mutating caller input tables.

## 5. Specification & Data Contracts

### 5.1 `DungeonTableLoader.luau` Additive Extension (`MatDrops`)
```luau
export type MatDropEntry = {
	itemId: number,
	minCount: number,
	maxCount: number,
	chance: number, -- clamped [0, 1]
}
```
- Add `matDrops: { MatDropEntry }` to `DungeonTableLoader.MonsterConfig`.
- Parse semicolon-delimited `MatDrops` column (e.g. `"101:1-3:0.80;102:1-1:0.35"`):
  - Format: `<itemId>:<min>-<max>:<chance>` (skip malformed segments, require `itemId > 0`, `minCount >= 1`, `maxCount >= minCount`, clamp `chance` to `[0, 1]`).
  - Empty or missing `MatDrops` produces `{}`.

### 5.2 `src/ReplicatedStorage/Shared/Util/MobMotionCodec.luau` (100% Pure Luau)
```luau
export type MobVisualState = "Dead" | "Idle" | "Chase" | "Attack"

export type MobMotionEntry = {
	mobId: number,
	monsterId: number,
	x: number,
	y: number,
	z: number,
	yawRad: number,
	hpRatio: number, -- [0, 1]
	state: MobVisualState,
}
```
Binary layout (loss-tolerant absolute snapshot; 24 mobs = `592` bytes, well under Roblox unreliable MTU):
- `MobMotionCodec.MAGIC = 0x57484D01` (`"WHM\x01"`)
- `MobMotionCodec.HEADER_BYTES = 16`: `[0..3] u32 magic`, `[4..7] u32 floor`, `[8..15] f64 serverTime`
- `MobMotionCodec.STRIDE_BYTES = 24` per entry:
  - `+0  u16` `mobId` (clamped `0..65535`)
  - `+2  u16` `monsterId` (clamped `0..65535`)
  - `+4  f32` `x` (non-finite -> `0`)
  - `+8  f32` `y` (non-finite -> `0`)
  - `+12 f32` `z` (non-finite -> `0`)
  - `+16 i16` `yawCentiDeg` (wrap degrees to `[-180, 180]`, `round(deg * 100)`, clamped `[-32768, 32767]`)
  - `+18 u16` `hpRatioU16` (`round(clamp(hpRatio, 0, 1) * 65535)`)
  - `+20 u8` `stateCode` (`0 = "Dead"`, `1 = "Idle"`, `2 = "Chase"`, `3 = "Attack"`)
  - `+21 u8` `0` (reserved)
  - `+22 u16` `0` (padding)
- Functions:
  1. `MobMotionCodec.encode(floor: number, serverTime: number, entries: { MobMotionEntry }): buffer`
  2. `MobMotionCodec.decode(packet: buffer): (number?, number?, { MobMotionEntry }?)`
     - Returns `(nil, nil, nil)` if `buffer.len(packet) < HEADER_BYTES`, `(len - HEADER_BYTES) % STRIDE_BYTES ~= 0`, or magic mismatches.
     - Unknown `stateCode` decodes safely to `"Dead"`.

### 5.3 `src/ServerScriptService/Server/Domain/FieldMobDomain.luau` (100% Pure Luau)
```luau
export type FieldMobState = {
	mobId: number,
	monsterId: number,
	homeX: number,
	homeZ: number,
	x: number,
	y: number,
	z: number,
	yawRad: number,
	hp: number,
	maxHp: number,
	baseMaxHp: number,
	alive: boolean,
	respawnAt: number?,
	targetUserId: number?,
	attackCooldownEnd: number,
	state: MobMotionCodec.MobVisualState,
}

export type FloorMobSwarmState = {
	floor: number,
	hpMultiplier: number,
	mobs: { FieldMobState },
}

export type FieldPlayerInput = {
	userId: number,
	x: number,
	z: number,
	alive: boolean,
}

export type CleaveCommand = {
	userId: number,
	attackerX: number,
	attackerZ: number,
	dirX: number,
	dirZ: number,
	range: number,
	halfAngleDeg: number,
	damage: number,
	maxTargets: number?, -- default 8
}

export type ItemDrop = {
	itemId: number,
	count: number,
}

export type MobHitEntry = {
	mobId: number,
	monsterId: number,
	x: number,
	y: number,
	z: number,
	appliedDamage: number,
	killed: boolean,
}

export type CleaveOutcome = {
	nextSwarm: FloorMobSwarmState,
	hits: { MobHitEntry },
	killedCount: number,
	totalHunterExp: number,
	droppedEggIds: { number },
	droppedItems: { ItemDrop },
}

export type MobAttackEvent = {
	mobId: number,
	monsterId: number,
	targetUserId: number,
	damage: number,
}
```
Constants (defaults inside `FieldMobDomain`):
- `AGGRO_RADIUS = 55`, `LEASH_RADIUS = 85`, `MOB_MOVE_SPEED = 11`, `SEPARATION_RADIUS = 4.5`, `ATTACK_RANGE = 5.5`, `ATTACK_COOLDOWN_SEC = 1.4`, `DEFAULT_MAX_TARGETS = 8`, `ARENA_EXCLUSION_PADDING = 10`, `DECK_WALL_PADDING = 10`.

Required pure functions:
1. `FieldMobDomain.createFloorSwarm(floorCfg: DungeonTableLoader.FloorConfig, data: DungeonTableLoader.LoadedDungeonData): FloorMobSwarmState`
   - Uses `DungeonLayoutRules.computeFloorLayout(floorCfg.floor, floorCfg.originY, data.dungeonSizeStuds)`.
   - Expands `floorCfg.mobPool` deterministically (`mobId = 1..totalCount`, skipping unknown `monsterId`).
   - Distributes `(homeX, homeZ)` deterministically across the **Field Zone** (`y = floorCfg.originY + 3`) such that every mob's home is:
     - Strictly inside the `500×500` deck (`|x| <= half - 10`, `|z| <= half - 10`),
     - Strictly outside `BossArena` (`dist(home, bossArenaCenter) >= bossArenaRadius + ARENA_EXCLUSION_PADDING`),
     - Clear of `dungeonEntrance` (at least `18` studs away so players don't spawn inside a mob pack!).
   - Initializes `hp = maxHp = baseMaxHp = monster.baseHp`, `alive = true`, `state = "Idle"`, `hpMultiplier = 1`.
2. `FieldMobDomain.syncPartyHpMultiplier(swarm: FloorMobSwarmState, hpMultiplier: number): FloorMobSwarmState`
   - Clamps non-finite or `<= 0` multiplier safely to `1`.
   - For each mob: `newMaxHp = math.max(1, math.floor(mob.baseMaxHp * mult + 0.5))`.
   - Living mobs preserve HP ratio (`hp = math.clamp(math.floor((mob.hp / mob.maxHp) * newMaxHp + 0.5), 1, newMaxHp)`); dead mobs keep `hp = 0`.
3. `FieldMobDomain.stepSwarm(swarm: FloorMobSwarmState, floorCfg: DungeonTableLoader.FloorConfig, data: DungeonTableLoader.LoadedDungeonData, players: { FieldPlayerInput }, now: number, dt: number, rng: () -> number): (FloorMobSwarmState, { MobAttackEvent })`
   - Clamps `dt` to `[0, 0.5]` (non-finite -> `0`).
   - Respawns dead mobs when `mob.respawnAt ~= nil and now >= mob.respawnAt` at `(homeX, homeZ)` with `hp = maxHp`, `alive = true`, `state = "Idle"`, `respawnAt = nil`, `targetUserId = nil`.
   - Eligible field targets: `player.alive == true`, finite coords, and `not DungeonLayoutRules.isInsideBossArena(player.x, player.z, layout)`.
   - Target acquisition: keeps `mob.targetUserId` if still eligible and within `LEASH_RADIUS` of `(homeX, homeZ)`; otherwise builds candidates within `AGGRO_RADIUS` of the mob and calls `TargetSelectionRules.selectTarget(candidates, { baseWeight = 10, threatWeight = 0, distWeight = 2, maxRange = AGGRO_RADIUS }, rng)`.
   - Steering & Attack:
     - If chasing a target: if distance `<= ATTACK_RANGE`, stops, faces target, and if `now >= mob.attackCooldownEnd`, sets `state = "Attack"`, `attackCooldownEnd = now + ATTACK_COOLDOWN_SEC`, and emits `MobAttackEvent` (`damage = monster.baseDamage`). Otherwise moves toward target at `MOB_MOVE_SPEED * dt` (`state = "Chase"`).
     - If no target: returns toward `(homeX, homeZ)` at `MOB_MOVE_SPEED * dt` (`state = "Idle"` once within `1.5` studs).
   - Applies pairwise separation push between alive mobs closer than `SEPARATION_RADIUS`, then clamps every alive mob strictly inside deck bounds and outside `bossArenaRadius + ARENA_EXCLUSION_PADDING`.
4. `FieldMobDomain.applyPlayerCleave(swarm: FloorMobSwarmState, floorCfg: DungeonTableLoader.FloorConfig, data: DungeonTableLoader.LoadedDungeonData, cmd: CleaveCommand, now: number, rng: () -> number): CleaveOutcome`
   - Rejects non-finite coordinates, `range <= 0`, or `damage <= 0` safely (returns copied swarm + empty `hits`).
   - Uses `DungeonLayoutRules.isPointInTelegraph` (`"Circle"` if `halfAngleDeg >= 180`, else `"Cone"` with `radius = range, halfAngleDeg = halfAngleDeg`) to collect all alive mobs in the cleave area.
   - Sorts candidates by ascending distance from `(attackerX, attackerZ)` (tie-break by ascending `mobId`) and caps hit count at `maxTargets` (default `8`).
   - Deducts `cmd.damage` from each hit mob; on kill (`hp <= 0`):
     - Sets `hp = 0`, `alive = false`, `state = "Dead"`, `targetUserId = nil`, `respawnAt = now + floorCfg.mobRespawnSec`.
     - Sums `monster.hunterExp` into `totalHunterExp`.
     - If `monster.eggDropId ~= nil` and `monster.eggDropChance > 0` and `rng() < monster.eggDropChance`, appends `monster.eggDropId` to `droppedEggIds`.
     - For each `entry` in `monster.matDrops`, if `entry.chance > 0` and `rng() < entry.chance`, rolls integer count in `[entry.minCount, entry.maxCount]` (using `rng()`) and aggregates/appends into `droppedItems`.
5. `FieldMobDomain.toMotionEntries(swarm: FloorMobSwarmState): { MobMotionCodec.MobMotionEntry }`
   - Emits deterministic array (ordered by `swarm.mobs`) with `hpRatio = if mob.alive and mob.maxHp > 0 then mob.hp / mob.maxHp else 0`.

## 6. Edge Cases to Cover in Tests
1. `tests/unit/DungeonTableLoader.spec.luau`:
   - Real `MonsterDataSheet.txt` loads `MossSlime` (`101:1-2:0.75`), `FangBoar` (`101:1-3:0.80` + `102:1-1:0.35`), and `AshWyvern` (3 mat drop rows); malformed `MatDrops` segments are skipped cleanly.
2. `tests/unit/MobMotionCodec.spec.luau`:
   - Roundtrips empty list, single entry, and 24-mob swarm (exact byte length `16 + 24 * N`), verifying `floor`, `serverTime`, `mobId`, `monsterId`, `x/y/z`, wrapped `yawRad` precision (`<= 0.01 deg`), `hpRatio` precision, and all 4 `MobVisualState` values (`Dead`, `Idle`, `Chase`, `Attack`).
   - Rejects short buffer, wrong magic header, and unaligned byte length with `(nil, nil, nil)`.
   - Handles `NaN`/`Inf` positions and out-of-range `hpRatio` (`-1`, `5`) without throwing.
3. `tests/unit/FieldMobDomain.spec.luau`:
   - `createFloorSwarm` spawns exact B1F `MobPool` count (`10 MossSlime + 6 FangBoar = 16 mobs`), every spawn strictly inside `500×500` deck, strictly outside Boss Arena, and clear of `dungeonEntrance`.
   - `syncPartyHpMultiplier` scales living mob `maxHp` and `hp` proportionally (`1.0 -> 1.7 -> 1.0`, preserving 50% HP ratio) while leaving dead mobs at `hp = 0`.
   - `stepSwarm` chases field player, ignores players inside Boss Arena, separates stacked mobs, stays outside Boss Arena exclusion zone, emits `MobAttackEvent` on cooldown, and respawns dead mobs at `now >= respawnAt`.
   - `applyPlayerCleave` hits multiple mobs in a single swing (respecting cone angle, range, and `maxTargets` cap), kills mobs, accumulates `totalHunterExp`, deterministically rolls `droppedEggIds` + `droppedItems` via injected `rng`, and never hits dead mobs or mobs behind the cone.
   - `toMotionEntries` roundtrips cleanly through `MobMotionCodec.encode` / `decode`.
   - Immutability check: input `FloorMobSwarmState` is never mutated.

## 7. Acceptance Criteria (Automated Tests Only)
- [ ] `MobMotionCodec.luau`, `FieldMobDomain.luau`, and `DungeonTableLoader.luau` are 100% pure Luau with `--!strict` (zero Roblox globals).
- [ ] `tests/unit/MobMotionCodec.spec.luau`, `tests/unit/FieldMobDomain.spec.luau`, and updated `tests/unit/DungeonTableLoader.spec.luau` cover every happy path and edge case above.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
