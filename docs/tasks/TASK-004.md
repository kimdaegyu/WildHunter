# TASK-004: M4 12-Player Circular Lobby + Whitebox Adapter, Vertical B1F–B15F Dungeons & Boss Action FSM

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Status**: TODO
- **Pillar**: BossAction / HackAndSlash / World Infra (Milestone M4 + Stage-1 Code Whitebox)

## 1. Goal
Implement WildHunter's M4 pure-Luau world/dungeon/boss rules AND the **Stage-1 Code Whitebox Lobby Adapter** so pressing Play in Roblox Studio immediately renders the exact 12-player circular lobby (ready for seamless Stage-2 swap with a Tripo 3D `PlayerPlotTemplate` prefab):
1. `LobbyLayoutRules`: 12 radial plots around `(0, 0)` driven by `ConstDataSheet` (`LobbyPlotCenterDist`, `LobbyPlotSideLength`, `LobbyPlotDummyOffset`), both plot & Training Dummy facing `(0, 0)`, slot assignment, and 1F opt-in PVP rules (`WeaponSheath` vs `WeaponGrip`).
2. `DungeonSessionRules`: B1F–B15F vertical `500×500×500` dungeons (max 4 players), immediate HP scale-up & 10-second delayed scale-down, Boss Arena participant lock + collision barrier + Boss-zone-only HP scaling + death respawn routing (`BossEntrance` vs `DungeonEntrance`).
3. `TargetSelectionRules`: Weighted Random Target Selection (threat + proximity + base weight).
4. `BossCombatFSM`: 4-axis boss damage (`Damage`, `StunDamage`, `KnockdownDamage`, `PartBreakDamage`), breakable parts with guaranteed bonus rewards, and `Idle -> Telegraph -> Active -> Recovery / Stunned / KnockedDown` FSM.
5. `LobbyWhiteboxAdapter` + `ServerBootstrap.server.luau`: Reads `ConstDataSheet` via `TableData`, clones `ServerStorage.Prefabs.PlayerPlotTemplate` if present (Stage-2 Tripo prefab) or builds a clean whitebox template automatically (Stage-1), and places all 12 plots + central `(0, 0)` Dungeon Portal in Workspace.

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Rules/LobbyLayoutRules.luau`
- `src/ReplicatedStorage/Shared/Rules/DungeonSessionRules.luau`
- `src/ReplicatedStorage/Shared/Rules/TargetSelectionRules.luau`
- `src/ReplicatedStorage/Shared/Rules/BossCombatFSM.luau`
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`
- `src/ServerScriptService/Server/ServerBootstrap.server.luau`
- `tests/unit/LobbyLayoutRules.spec.luau`
- `tests/unit/DungeonSessionRules.spec.luau`
- `tests/unit/TargetSelectionRules.spec.luau`
- `tests/unit/BossCombatFSM.spec.luau`
- `tests/sim/BossTimelines.spec.luau`

### Out of Scope (Do NOT touch)
- Client HUD/Input controllers, Combat VFX/Animations, DataStore live save wiring, `TASK-001`–`TASK-003` rule files.
- Do NOT edit `.xlsx` files or `scripts/sync_*.py`.

## 3. Reference & Mandatory Rules
- **Roblox + Lune Dual Sibling Import Rule** (for any module under `Shared/Rules/`):
  ```luau
  local loadModule = require :: any
  local WeightedRollRules = if script
  	then require((script.Parent :: any).WeightedRollRules)
  	else loadModule("./WeightedRollRules")
  ```
- Seeded M4 serialized tables under `src/ReplicatedStorage/Shared/Table/`:
  - `ConstDataSheet.txt` (`LobbyMaxPlayers=12`, `LobbyPlotCenterDist=130`, `LobbyPlotSideLength=44`, `LobbyPlotDummyOffset=28`, `DungeonMaxPlayers=4`, `DungeonSizeStuds=500`, `DungeonFloorCount=15`, `HpScaleDownDelaySec=10`)
  - `DungeonDataSheet.txt` (`Floor 1..15`, `OriginY = -500..-7500`, `HpMult2P=1.7`, `HpMult3P=2.4`, `HpMult4P=3.2`)
  - `BossPartDataSheet.txt` (`MonsterId=101`: `Horn`, `Tail`, `Wing`)
  - `BossPatternDataSheet.txt` (`MonsterId=101`: `ClawSwipe`, `TailSweep`, `LungingBite`, `AshRoarSlam`)
- Pure modules under `Shared/Rules/` MUST NOT reference `game`, `workspace`, `Vector3`, `CFrame`, or `Instance`. Only `LobbyWhiteboxAdapter.luau` and `ServerBootstrap.server.luau` use Roblox APIs.

## 4. Specification & Data Contracts

### 4.1 `LobbyLayoutRules.luau`
```luau
export type Vec3 = { x: number, y: number, z: number }
export type Vec2 = { x: number, z: number }

export type LobbyLayoutConfig = {
	maxPlayers: number, -- 12
	plotCenterDist: number, -- 130
	plotSideLength: number, -- 44
	dummyOffset: number, -- 28
	groundY: number?, -- default 0
}

export type PlotTransform = {
	slotIndex: number, -- 1..maxPlayers
	angleRad: number,
	plotCenter: Vec3,
	facingToOrigin: Vec2, -- unit vector pointing from plotCenter toward (0, 0)
	dummyPos: Vec3, -- plotCenter + facingToOrigin * dummyOffset
	dummyFacing: Vec2, -- equals facingToOrigin (also faces (0, 0))
	eggLocalOffsets: { Vec2 }, -- 4 egg nest positions inside the square pen
	penInnerHalfSize: number, -- math.max(1, plotSideLength / 2 - 3)
}

export type LobbySlotState = {
	maxPlayers: number,
	ownerBySlot: { [number]: number }, -- slotIndex -> userId
	slotByUser: { [number]: number }, -- userId -> slotIndex
	pvpEnabledByUser: { [number]: boolean },
}
```
Required pure functions (immutable):
1. `LobbyLayoutRules.computeAllPlots(config: LobbyLayoutConfig): { PlotTransform }`
   - Places `i = 1..maxPlayers` at `angleRad = (i - 1) * (2 * math.pi / maxPlayers)`.
   - `plotCenter = { x = math.cos(angleRad) * plotCenterDist, y = groundY, z = math.sin(angleRad) * plotCenterDist }`.
   - `facingToOrigin = { x = -math.cos(angleRad), z = -math.sin(angleRad) }`.
   - `dummyPos = { x = plotCenter.x + facingToOrigin.x * dummyOffset, y = groundY, z = plotCenter.z + facingToOrigin.z * dummyOffset }`.
   - `dummyFacing = { x = facingToOrigin.x, z = facingToOrigin.z }`.
2. `LobbyLayoutRules.checkPlotsNonOverlapping(plots: { PlotTransform }, sideLength: number): boolean`
   - Verifies pairwise center distance on XZ between distinct plots is strictly greater than `sideLength * math.sqrt(2)` or conservative square-chord bound (at minimum `> sideLength`). Use exact radial chord check: for adjacent plots, `chordDist > sideLength` (return `true` if all pairs have `dist > sideLength`).
3. `LobbyLayoutRules.createState(maxPlayers: number): LobbySlotState`
4. `LobbyLayoutRules.assignSlot(state, userId): (boolean, LobbySlotState | string, number?)` — returns lowest free slot `1..maxPlayers` (or existing slot if already assigned); rejects `"LobbyFull"`.
5. `LobbyLayoutRules.releaseSlot(state, userId): LobbySlotState`
6. `LobbyLayoutRules.setPvpEnabled(state, userId, enabled: boolean): LobbySlotState`
7. `LobbyLayoutRules.canPvpDamage(state, attackerUserId, targetUserId): boolean` — `true` ONLY when `attacker ~= target` AND both have `pvpEnabled == true`.
8. `LobbyLayoutRules.getWeaponAttachmentName(pvpEnabled: boolean): "WeaponGrip" | "WeaponSheath"` — `On -> "WeaponGrip"`, `Off -> "WeaponSheath"`.

### 4.2 `DungeonSessionRules.luau`
```luau
export type HpMultipliers = {
	[number]: number, -- 1 -> 1.0, 2 -> 1.7, 3 -> 2.4, 4 -> 3.2
}

export type ScaledEntity = {
	baseMaxHp: number,
	maxHp: number,
	currentHp: number,
	effectivePlayerCount: number,
	pendingScaleDown: { targetCount: number, applyAt: number }?,
}

export type DungeonSessionState = {
	floor: number,
	maxPlayers: number, -- 4
	scaleDownDelaySec: number, -- 10
	dungeonPlayers: { [number]: boolean }, -- userId -> true
	bossZonePlayers: { [number]: boolean }, -- userId -> true
	encounterParticipants: { [number]: boolean }, -- locked snapshot when boss fight begins
	bossEncounterActive: boolean,
	barrierActive: boolean,
	fieldMobScaling: ScaledEntity,
	bossScaling: ScaledEntity,
}

export type RespawnDestination = "BossEntrance" | "DungeonEntrance"
```
Required pure functions (immutable):
1. `DungeonSessionRules.getFloorOriginY(floor: number, sizeStuds: number?): number` -> `-(sizeStuds or 500) * floor`.
2. `DungeonSessionRules.createSession(floor, maxPlayers, scaleDownDelaySec, sampleMobBaseHp, bossBaseHp): DungeonSessionState`
3. `DungeonSessionRules.updateEntityScaling(entity, targetCount, now, hpMults, delaySec): ScaledEntity`
   - Clamps `targetCount = math.clamp(targetCount, 1, 4)` for HP multiplier lookup (`mult = hpMults[clamped] or 1`).
   - If `clamped > entity.effectivePlayerCount`: scales `maxHp` and `currentHp` **immediately** preserving `hpRatio = currentHp / maxHp`, clears `pendingScaleDown`.
   - If `clamped < entity.effectivePlayerCount`: sets/updates `pendingScaleDown = { targetCount = clamped, applyAt = now + delaySec }` without reducing HP yet.
   - If `clamped == entity.effectivePlayerCount`: clears `pendingScaleDown`.
4. `DungeonSessionRules.tickScaling(entity, now, hpMults): ScaledEntity`
   - If `pendingScaleDown ~= nil and now >= pendingScaleDown.applyAt`, applies the lower multiplier preserving `hpRatio` and clears `pendingScaleDown`.
5. `DungeonSessionRules.joinDungeon(state, userId, now, hpMults)` — rejects `"DungeonFull"` when count >= `maxPlayers`; scales `fieldMobScaling` immediately.
6. `DungeonSessionRules.leaveDungeon(state, userId, now, hpMults)` — removes from `dungeonPlayers`, `bossZonePlayers`, `encounterParticipants`; schedules 10s delayed scale-down on field mobs & boss; if `bossZonePlayers` becomes empty, deactivates barrier (`barrierActive = false`, `bossEncounterActive = false`) and resets boss HP.
7. `DungeonSessionRules.enterBossZone(state, userId, now, hpMults)` — rejects `"NotInDungeon"` or `"BarrierLocked"` (if `barrierActive == true` and user is not already a participant); updates `bossScaling` based on `#bossZonePlayers`.
8. `DungeonSessionRules.leaveBossZone(state, userId, now, hpMults)` — rejects `"BarrierLocked"` if `barrierActive == true` (cannot walk out mid-fight!); when allowed, updates `bossScaling` with 10s delay.
9. `DungeonSessionRules.startBossEncounter(state): (boolean, DungeonSessionState | string)` — requires at least 1 player in `bossZonePlayers` (`"NoPlayersInBossZone"`); locks `encounterParticipants = clone(bossZonePlayers)`, sets `bossEncounterActive = true`, `barrierActive = true`.
10. `DungeonSessionRules.onPlayerDeath(state, userId, now, hpMults): (DungeonSessionState, RespawnDestination)`
    - If `bossZonePlayers[userId]` is true: removes user from `bossZonePlayers` & `encounterParticipants`, returns `"BossEntrance"`, updates `bossScaling` (10s delay), and if `bossZonePlayers` is now empty -> `barrierActive = false`, `bossEncounterActive = false`, resets boss HP to full!
    - Otherwise: returns `"DungeonEntrance"`.
11. `DungeonSessionRules.tick(state, now, hpMults): DungeonSessionState` — ticks both `fieldMobScaling` and `bossScaling`.

### 4.3 `TargetSelectionRules.luau`
```luau
export type TargetCandidate = {
	userId: number,
	distance: number,
	recentThreat: number,
	alive: boolean?,
}

export type TargetWeightProfile = {
	baseWeight: number?, -- default 10
	threatWeight: number,
	distWeight: number,
	maxRange: number?, -- default 60
}

TargetSelectionRules.computeWeight(candidate: TargetCandidate, profile: TargetWeightProfile): number
TargetSelectionRules.selectTarget(candidates: { TargetCandidate }, profile: TargetWeightProfile, rng: () -> number): number?
```
- Filters out `alive == false`.
- `proximityScore = math.max(0, 1 - (math.max(0, candidate.distance) / math.max(1, maxRange))) * 100`.
- `weight = math.max(0.01, baseWeight + math.max(0, candidate.recentThreat) * profile.threatWeight + proximityScore * profile.distWeight)`.
- Uses `WeightedRollRules.roll` with `rng` so selection is genuinely **Weighted Random Target Selection** (higher threat/closer players have higher probability, never deterministic ping-pong).

### 4.4 `BossCombatFSM.luau`
```luau
export type BossPhase = "Idle" | "Telegraph" | "Active" | "Recovery" | "Stunned" | "KnockedDown" | "Dead"

export type BossPartConfig = {
	breakPartId: string, -- "Horn", "Tail", "Wing"
	hitZone: "Weak" | "Normal" | "Armored",
	hitZoneMult: number,
	breakThresholdRatio: number,
	breakRewardItemId: number,
	breakRewardCount: number,
}

export type BossPatternConfig = {
	id: number,
	patternCode: string,
	weight: number,
	minRange: number,
	maxRange: number,
	telegraphSec: number,
	hitStartSec: number,
	hitEndSec: number,
	recoveryEndSec: number,
	damageMult: number,
	targetThreatWeight: number,
	targetDistWeight: number,
	animClipName: string,
}

export type BossHitInput = {
	damage: number,
	stunDamage: number,
	knockdownDamage: number,
	partBreakDamage: number,
	partId: string?, -- optional breakable part hit ("Horn", "Tail", "Wing")
}

export type BossHitResult = {
	state: BossState,
	appliedHpDamage: number,
	triggeredStun: boolean,
	triggeredKnockdown: boolean,
	brokenPartId: string?,
	bonusDrop: { itemId: number, count: number }?,
	bossKilled: boolean,
}
```
Required pure functions (immutable):
1. `BossCombatFSM.createInitial(maxHp, stunThreshold, knockdownThreshold, parts: { BossPartConfig }): BossState`
   - Initializes each part's `threshold = math.max(1, math.floor(maxHp * part.breakThresholdRatio + 0.5))`, `accumulated = 0`, `broken = false`.
2. `BossCombatFSM.applyHit(state, hit: BossHitInput, partsById: { [string]: BossPartConfig }): BossHitResult`
   - Applies `hitZoneMult` from `partsById[hit.partId]` if `partId` provided.
   - Deducts `appliedHpDamage` from `hp`; if `hp <= 0`, sets `phase = "Dead"`, `bossKilled = true`.
   - Accumulates `stunAccum += hit.stunDamage`: when `stunThreshold > 0 and stunAccum >= stunThreshold`, resets `stunAccum = 0`, enters `"Stunned"` (e.g. `stunDuration = 3.0s`), raises threshold slightly (`* 1.25`) to prevent infinite stun-lock!
   - Accumulates `knockdownAccum += hit.knockdownDamage`: same trigger for `"KnockedDown"` (`3.5s`, escalating threshold `* 1.25`).
   - Accumulates `part.accumulated += hit.partBreakDamage` on non-broken part: when `>= part.threshold`, marks `part.broken = true` (one-time per encounter!), sets `brokenPartId` and `bonusDrop = { itemId = part.breakRewardItemId, count = part.breakRewardCount }`.
3. `BossCombatFSM.choosePattern(patterns, targetDistance, rng): BossPatternConfig?` — filters patterns matching `[minRange, maxRange]` (fallback to all patterns if none match) and selects via `WeightedRollRules.roll`.
4. `BossCombatFSM.startPattern(state, pattern: BossPatternConfig): BossState` — enters `"Telegraph"`, `phaseElapsed = 0`, `activePattern = pattern`.
5. `BossCombatFSM.step(state, dt: number): (BossState, { string })` — transitions `Telegraph -> Active` at `hitStartSec` (emits `"HitStart"`), `Active -> Recovery` at `hitEndSec` (emits `"HitEnd"`), `Recovery -> Idle` at `recoveryEndSec`, and `Stunned`/`KnockedDown -> Idle` when status timer ends.

### 4.5 Stage-1 Whitebox Adapter (`LobbyWhiteboxAdapter.luau` + `ServerBootstrap.server.luau`)
- Reads `LobbyMaxPlayers`, `LobbyPlotCenterDist`, `LobbyPlotSideLength`, `LobbyPlotDummyOffset` from `ReplicatedStorage.Core.TableData.rows("ConstDataSheet")`.
- Calls `LobbyLayoutRules.computeAllPlots(...)` to get all 12 transforms.
- Creates a `Workspace.WildHunterLobby` folder (reusing cleanly if empty):
  1. Central plaza floor disk/platform + `(0, 0)` Dungeon Portal ring (`Lobby_DungeonPortal`).
  2. Checks `ServerStorage.Prefabs:FindFirstChild("PlayerPlotTemplate")`:
     - **If present (Stage-2 Tripo prefab)**: clones it directly for each of the 12 slots and pivots to `CFrame.lookAt(center, Vector3.new(0, groundY, 0))`!
     - **If absent (Stage-1 Code Whitebox)**: builds one clean whitebox `PlayerPlotTemplate` model (anchored ground pad of `sideLength × sideLength`, 4 fence walls with front arch opening, 4 egg nest pads `EggSlot_1..4`, owner sign `SurfaceGui`/`BillboardGui`, and a `TrainingDummy` model positioned at `dummyOffset` facing `(0, 0)`) and clones it to all 12 slots!
- `ServerBootstrap.server.luau`: boots `LobbyWhiteboxAdapter.init()`, hooks `Players.PlayerAdded` / `Players.PlayerRemoving` to assign/release lobby plot slots using `LobbyLayoutRules` and update each plot's `OwnerUserId` attribute.
- Must pass `selene src` and `stylua --check` with 0 warnings!

## 5. Edge Cases to Cover in Tests
1. `LobbyLayoutRules`:
   - All 12 plots sit at exact radius `130` (`LobbyPlotCenterDist`), non-overlapping (`checkPlotsNonOverlapping == true`), and every `plotFacing` & `dummyFacing` points directly toward `(0, 0)` (dot product with `-plotCenter / |plotCenter|` equals `1.0`).
   - Dummy sits at exact distance `130 - 28 = 102` from `(0, 0)`.
   - Slot assignment rejects 13th player (`"LobbyFull"`), releases cleanly on leave; PVP damage blocked unless BOTH players have `pvpEnabled == true`; weapon attachment returns `"WeaponSheath"` (Off) vs `"WeaponGrip"` (On).
2. `DungeonSessionRules`:
   - `Floor 1` -> `OriginY = -500`, `Floor 15` -> `OriginY = -7500`.
   - 2nd player joins -> field mob HP increases immediately (`1.7x`, ratio preserved); player leaves -> HP does NOT drop at `t + 9.9s`, drops cleanly at `t + 10.0s`; if another player joins at `t + 5s`, pending scale-down cancels!
   - Boss HP scales ONLY with `bossZonePlayers`, not players still in the field mob zone.
   - Starting boss fight locks barrier: outsiders cannot enter (`"BarrierLocked"`), participants cannot walk out (`"BarrierLocked"`).
   - Death in boss zone -> `"BossEntrance"`; death in field zone -> `"DungeonEntrance"`; when last player in boss zone dies -> `barrierActive == false` and boss resets!
3. `TargetSelectionRules`: Higher threat/closer player receives proportionally higher weight; dead players (`alive = false`) are never picked.
4. `BossCombatFSM`:
   - `Horn` (`Weak`, `1.5x`) deals `1.5x` HP damage and breaks once at threshold, granting `{ itemId = 105, count = 1 }`; hitting broken `Horn` again does NOT drop a second reward.
   - Stun & Knockdown thresholds trigger states and escalate thresholds (`* 1.25`) on repeat.
5. `tests/sim/BossTimelines.spec.luau`:
   - Loads real `ConstDataSheet.txt`, `DungeonDataSheet.txt`, `BossPartDataSheet.txt`, `BossPatternDataSheet.txt`, `MonsterDataSheet.txt`, `ItemDataSheet.txt` via `CsvParser`.
   - Verifies all 15 dungeon floors (`OriginY = -500 * floor`), all BossPart/BossPattern FK integrity, 12-player lobby non-overlap with real `ConstDataSheet` numbers, and every boss pattern has `TelegraphSec >= 0.45` (reactable dodge window > `DodgeIFrameStartSec`).

## 6. Acceptance Criteria (Automated Tests Only)
- [ ] All 4 pure rule modules + Stage-1 whitebox adapter (`LobbyWhiteboxAdapter.luau` + `ServerBootstrap.server.luau`) implemented with `--!strict`.
- [ ] Zero Roblox engine globals in `Shared/Rules/*`.
- [ ] All 5 new test specs pass deterministically in Lune.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
