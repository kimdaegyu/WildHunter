# TASK-167: Phase 1A — Pure Luau Boss Pattern Stages, Hazard Geometry (`Instant`/`Swept`/`Periodic`), & 6-State `BossDamageState`

- **Owner**: Cursor CLI (`Grok 4.7 High`) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (verify.ps1 exit 0; 891/891 tests)
- **Pillar**: BossAction

## 1. Goal
Build the 100% pure-Luau foundation for **Phase 1** of [BOSS_PATTERN_AND_AGGRO_DESIGN.md](../BOSS_PATTERN_AND_AGGRO_DESIGN.md):
1. Server-authoritative stage-clock & geometry evaluation (`BossPatternStageRules.luau`) with strict shape validation, `OriginRef` / `LockAtSec`, and `{ resetSeq, castId, stageId, hazardId, seq }` telegraph packet contracts — 100% parity with the existing 4 legacy patterns (`56` rows).
2. Deterministic active-hazard manager (`BossHazardRules.luau`) with `MAX_HAZARDS = 24`, safe-area-first group reservation, `Instant` / `Swept` / `Periodic` evaluation, same-tick hit deduplication, and `resetSeq` cleanup.
3. Six-state `BossDamageState` (`Vulnerable`, `HyperArmor`, `SuperArmorHard`, `Invulnerable`, `Reflect`, `GroggyExpose`) in `BossCombatFSM.luau`, including `pendingStatusBreak` for `SuperArmorHard`, per-`attackSerial` 1-time `Reflect`, and reward-blocking `grantHitRewards` — 100% backward compatible with all existing tests.

## 2. Scope & Files
### Create / Modify
- **Create** `src/ReplicatedStorage/Shared/Rules/BossPatternStageRules.luau`
- **Create** `src/ReplicatedStorage/Shared/Rules/BossHazardRules.luau`
- **Modify** `src/ReplicatedStorage/Shared/Rules/BossCombatFSM.luau`
- **Create** `tests/unit/BossPatternStageRules.spec.luau`
- **Create** `tests/unit/BossHazardRules.spec.luau`
- **Modify** `tests/unit/BossCombatFSM.spec.luau`
- **Modify** `tests/sim/BossTimelines.spec.luau`
- **Modify** `tests/sim/BossPartCombatSim.spec.luau`

### Out of Scope (Do NOT touch)
- Any Server/Client Adapters (`DungeonRuntimeAdapter.luau`, `CombatRuntimeAdapter.luau`, `DungeonRuntimeDomain.luau`, `RemoteNames.luau`, `BossTelegraphController.luau`) — handled in `TASK-168`.
- Any Excel/CSV data sheets (`BossPatternDataSheet.xlsx`, `MonsterDataSheet.xlsx`, `SoundDataSheet.xlsx`, `WildHunter.csv`) — keep all 56 legacy rows intact.
- `docs/HANDOFF.md` or any Studio prefabs/scenes.

## 3. Specification & Data Contracts

### 3.1 `BossPatternStageRules.luau` (100% Pure Luau — ZERO Roblox Globals)
Use dual-import for sibling `DungeonLayoutRules` if needed:
```luau
local loadModule = require :: any
local DungeonLayoutRules = if script
	then require((script.Parent :: any).DungeonLayoutRules)
	else loadModule("./DungeonLayoutRules")
```

Exported types:
```luau
export type OriginRef = "BossStart" | "BossLanding" | "TargetPos" | "ArenaCenter"
export type DefenseTag = "Unblockable" | "Blockable" | "Jump" | "Gimmick"
export type HitMode = "Instant" | "Swept" | "Periodic"
export type StageShape = "Circle" | "Cone" | "Rect" | "Line" | "Donut" | "Cross" | "Star" | "Pizza" | "ExpandingJumpRing"
export type TelegraphPacketKind = "Spawn" | "Lock" | "Cancel" | "End" | "SnapshotSync"

export type StageGeometry = {
	shape: StageShape,
	radius: number?,         -- Circle, Cone, Pizza, ExpandingJumpRing (currentR)
	innerRadius: number?,    -- Donut (required > 0 and < outerRadius)
	outerRadius: number?,    -- Donut
	length: number?,         -- Rect, Line, Cross (armLength), Star (armLength)
	width: number?,          -- Rect, Line, Cross, Star
	halfAngleDeg: number?,   -- Cone (0..180)
	angleRad: number?,       -- Cross/Star/Pizza startAngle rotation offset
	rayCount: number?,       -- Star (3..12)
	sliceCount: number?,     -- Pizza (2..16)
	activeMask: { [number]: boolean }?, -- Pizza 1-based slice indices that deal damage
	ringThickness: number?,  -- ExpandingJumpRing (default 4.5)
	waveHeight: number?,     -- ExpandingJumpRing (default 4.0)
	isSafeArea: boolean?,    -- Visual/logic flag separating SafeArea from Gimmick
}

export type ResolvedStageState = {
	resetSeq: number,
	castId: number,
	stageId: number,
	patternCode: string,
	originRef: OriginRef,
	defenseTag: DefenseTag,
	hitMode: HitMode,
	geometry: StageGeometry,
	originX: number,
	originZ: number,
	dirX: number,
	dirZ: number,
	floorY: number,
	startServerTime: number,
	lockAtServerTime: number,
	hitStartServerTime: number,
	hitEndServerTime: number,
	locked: boolean,
	seq: number,
	tickIntervalSec: number?,
}

export type PlayerPointSample = {
	userId: number,
	prevX: number,
	prevZ: number,
	x: number,
	z: number,
	footY: number, -- Ground-relative foot elevation (footY - floorY)
}
```

Required exported functions:
1. **`BossPatternStageRules.isKnownShape(raw: any): boolean`**
   - Returns `true` ONLY for the 9 exact strings in `StageShape`. Unknown strings MUST return `false` (never silently coerce to `"Circle"` or `"Cone"`).
2. **`BossPatternStageRules.validateGeometry(geo: StageGeometry): (boolean, string?)`**
   - Rejects unknown shapes (`"UnknownShape"`), non-finite or `<= 0` required dimensions, `Donut` with `innerRadius >= outerRadius`, `Cone` with `halfAngleDeg <= 0 or halfAngleDeg > 180`, `Pizza` with `sliceCount < 2`.
3. **`BossPatternStageRules.buildLegacyStageFromPattern(pattern: any, opts: { resetSeq: number, castId: number, originX: number, originZ: number, dirX: number, dirZ: number, floorY: number, startServerTime: number, speedMult: number?, effectiveRange: number? }): (ResolvedStageState?, string?)`**
   - Maps legacy `BossPatternDataSheet` rows (`ClawSwipe`/`Cone`, `TailSweep`/`Cone 180°`, `LungingBite`/`Line`, `AshRoarSlam`/`Circle`) cleanly to `ResolvedStageState` with `stageId = 1`, `hitMode = "Instant"`, `defenseTag = "Unblockable"`.
   - Scales `lockAtSec` (`pattern.trackStopSec or pattern.telegraphSec`), `hitStartSec`, `hitEndSec` by `1 / speedMult` (default `speedMult = 1`) so server judgment clock and client telegraph fill clock stay 100% synchronized even under Enrage.
   - `Cone` width (`hitboxWidth`) uses half-angle `hitboxWidth * 0.5` (preserving exact parity with `BossPoseRules.telegraphSpecForPattern` and `DungeonLayoutRules.isPointInTelegraph`!).
   - `Line` maps to `shape = "Line"`, `length = effectiveRange or hitboxRange`, `width = hitboxWidth`.
4. **`BossPatternStageRules.updateAimBeforeLock(stage: ResolvedStageState, nowServerTime: number, originX: number, originZ: number, dirX: number, dirZ: number): (ResolvedStageState, boolean)`**
   - Returns `(nextStage, didLock)`.
   - If already `stage.locked`, returns copy unchanged and `didLock = false` (never mutates direction after lock!).
   - Updates `originX/originZ` (when `originRef == "BossStart"` or `"TargetPos"`) and normalized `(dirX, dirZ)`.
   - If `nowServerTime >= stage.lockAtServerTime`, sets `locked = true`, increments `seq += 1`, and returns `didLock = true`.
5. **`BossPatternStageRules.isPointInGeometry(originX: number, originZ: number, dirX: number, dirZ: number, px: number, pz: number, geo: StageGeometry): boolean`**
   - Exact deterministic 2D math for all 8 static shapes:
     - `Circle`: `distSq <= r^2`
     - `Donut`: `innerR^2 <= distSq <= outerR^2`
     - `Cone`: identical to `DungeonLayoutRules` (`distSq <= r^2` and `halfAngleDeg >= 180` or `dot >= cos(rad(halfAngleDeg))`)
     - `Rect` / `Line`: `0 <= along <= length` and `math.abs(perp) <= width * 0.5`
     - `Cross`: union of two orthogonal centered axes (`-length <= along <= length` and `abs(perp) <= width * 0.5`) rotated by `angleRad or 0`
     - `Star`: union of `rayCount` evenly spaced rays (`0 <= along <= length`, `abs(perp) <= width * 0.5`)
     - `Pizza`: `distSq <= r^2`, computes slice index `idx = math.floor(normAngle / sliceSpan) + 1` (deterministic boundary ownership `[low, high)`), returns `activeMask[idx] == true`
6. **`BossPatternStageRules.isSweptRingHit(originX: number, originZ: number, floorY: number, prevRingR: number, nextRingR: number, thickness: number, waveHeight: number, sample: PlayerPointSample): boolean`**
   - First checks ground-relative foot elevation: if `(sample.footY - floorY) >= waveHeight`, returns `false` (jumped over!).
   - Otherwise checks if player's radial distance segment `[prevDist, nextDist]` crosses or overlaps the moving ring interval `[prevRingR - halfT, nextRingR + halfT]` (using continuous relative motion `f(t) = dist(p(t), origin) - ringR(t)` over `t in [0, 1]`, guaranteeing a player running opposite to the ring cannot tunnel through it!).
7. **`BossPatternStageRules.buildPacket(kind: TelegraphPacketKind, stage: ResolvedStageState, serverNow: number): { [string]: any }`**
   - Builds a compact immutable payload containing `{ kind, resetSeq, castId, stageId, patternCode, defenseTag, hitMode, geometry, originX, originZ, dirX, dirZ, floorY, startServerTime, lockAtServerTime, hitStartServerTime, hitEndServerTime, locked, seq, serverNow }`.
   - Also export `BossPatternStageRules.isPacketStale(packetResetSeq: number, currentResetSeq: number, packetSeq: number, lastSeq: number?, hitEndServerTime: number, nowServerTime: number): boolean` so clients discard stale/expired events deterministically.

---

### 3.2 `BossHazardRules.luau` (100% Pure Luau — ZERO Roblox Globals)
Pure deterministic manager for concurrent boss hazards (`Instant`, `Swept`, `Periodic`), enforcing `MAX_HAZARDS = 24` and safe-area-first reservation.

Exported types & constants:
```luau
BossHazardRules.MAX_HAZARDS = 24

export type HazardSpec = {
	hazardId: number,
	resetSeq: number,
	castId: number,
	groupId: string?,       -- Pairs a SafeArea with its corresponding AoE attack
	dedupeGroup: string?,   -- Same-tick multi-overlap merge key (e.g. "P015_Drop")
	isSafeArea: boolean?,
	hitMode: BossPatternStageRules.HitMode,
	defenseTag: BossPatternStageRules.DefenseTag,
	geometry: BossPatternStageRules.StageGeometry,
	originX: number,
	originZ: number,
	dirX: number,
	dirZ: number,
	floorY: number,
	damage: number,
	startTime: number,
	hitStartTime: number,
	expiresAt: number,
	tickIntervalSec: number?, -- Required > 0 for Periodic
	ringStartR: number?,      -- Swept ExpandingJumpRing
	ringSpeed: number?,
	ringMaxR: number?,
	fired: boolean?,
	lastTickAt: number?,
	lastRingR: number?,
	persistOnCancel: boolean?, -- True for already-placed residual poison/lava
}

export type HazardWorld = {
	resetSeq: number,
	nextHazardId: number,
	hazards: { HazardSpec },
}

export type HazardHitEvent = {
	userId: number,
	hazardId: number,
	damage: number,
	defenseTag: BossPatternStageRules.DefenseTag,
	dedupeGroup: string?,
}
```

Required exported functions:
1. `BossHazardRules.createWorld(resetSeq: number): HazardWorld`
2. `BossHazardRules.reserveGroup(world: HazardWorld, specs: { HazardSpec }): (boolean, HazardWorld, { number })`
   - **Safe-Area-First Atomic Reservation**: Validates every spec's geometry via `BossPatternStageRules.validateGeometry`. If `#world.hazards + #specs > MAX_HAZARDS`, returns `(false, unchangedWorld, {})` — NEVER spawns an AoE attack without its paired `SafeArea`! Sorts `isSafeArea == true` specs first when inserting.
3. `BossHazardRules.step(world: HazardWorld, now: number, dt: number, players: { BossPatternStageRules.PlayerPointSample }): (HazardWorld, { HazardHitEvent })`
   - Evaluates active hazards (`now >= hitStartTime and now <= expiresAt`):
     - Collects active `SafeArea` zones per `groupId` first; players inside a matching `SafeArea` are protected from non-safe hazards in the same `groupId`.
     - `Instant`: fires once when `not fired and now >= hitStartTime`, sets `fired = true`.
     - `Swept`: advances `ringR = math.min(ringMaxR, lastRingR + ringSpeed * dt)`, tests `BossPatternStageRules.isSweptRingHit`, hits each `userId` at most once per hazard (`hitUsers` map).
     - `Periodic`: fires when `lastTickAt == nil or (now - lastTickAt) >= tickIntervalSec`.
   - **Same-Tick Dedupe**: If two hazards with the same non-empty `dedupeGroup` hit the same `userId` in the same `step` call, emit only ONE `HazardHitEvent` (highest `damage`).
   - Prunes expired hazards (`now > expiresAt` or single-fire `Instant` after `now >= expiresAt`).
4. `BossHazardRules.cancelUnfired(world: HazardWorld, castId: number?): HazardWorld`
   - Removes hazards where `not fired` (or `not persistOnCancel`) matching `castId` (or all casts if `castId == nil`), keeping already-placed `persistOnCancel == true` residual hazards until expiry.
5. `BossHazardRules.resetForEncounter(world: HazardWorld, newResetSeq: number): HazardWorld`
   - Clears ALL hazards immediately and updates `resetSeq = newResetSeq`.

---

### 3.3 `BossCombatFSM.luau` Extension (100% Backward Compatible)
Add 6-state damage handling without breaking ANY existing test:
```luau
export type BossDamageState =
	"Vulnerable"
	| "HyperArmor"
	| "SuperArmorHard"
	| "Invulnerable"
	| "Reflect"
	| "GroggyExpose"

export type PendingStatusBreak = "Knockdown" | "Stun" | "PartBreak"
```
Extend `BossPatternConfig` (all optional so existing 56 rows stay valid):
- `castDamageState: BossDamageState?`
- `activeDamageState: BossDamageState?`
- `recoveryDamageState: BossDamageState?`
- `superArmorHardDmgMult: number?` (default `0.85`)
- `reflectDamageRatio: number?` (default `0.35`, fraction of incoming raw damage reflected)

Extend `BossState`:
- `damageStateOverride: BossDamageState?` (optional runtime override, e.g. for Reflect/Invulnerable phase)
- `reflectStartedAt: number?`
- `reflectedAttackSerials: { [number]: boolean }`
- `pendingStatusBreak: PendingStatusBreak?`

Extend `BossHitInput` (all optional):
- `attackSerial: number?`
- `attackStartedAt: number?`
- `now: number?`

Extend `BossHitResult`:
- `damageState: BossDamageState`
- `grantHitRewards: boolean` (`false` when `Dead`, `Invulnerable`, or `Reflect`; `true` otherwise)
- `reflectedDamage: number` (`> 0` only on first hit of an eligible `attackSerial` during `Reflect`)

Exact behavior rules:
1. **`BossCombatFSM.resolveDamageState(state: BossState): BossDamageState`**:
   - If `state.damageStateOverride ~= nil`, return it.
   - If `state.phase == "Telegraph"` and `state.activePattern ~= nil` and `state.activePattern.castDamageState ~= nil`, return `castDamageState`.
   - If `state.phase == "Active"` and `state.activePattern ~= nil` and `state.activePattern.activeDamageState ~= nil`, return `activeDamageState`.
   - If `state.phase == "Recovery"` and `state.activePattern ~= nil` and `state.activePattern.recoveryDamageState ~= nil`, return `recoveryDamageState`.
   - Otherwise default to `"Vulnerable"` *(preserves 100% backward compatibility with existing `BossCombatFSM.spec.luau` Flinch-during-Telegraph tests!)*.
2. **`Invulnerable`**:
   - Returns `appliedHpDamage = 0`, `grantHitRewards = false`, `reflectedDamage = 0`, zero stun/knockdown/partBreak/flinch accumulation.
3. **`Reflect`**:
   - Returns `appliedHpDamage = 0`, `grantHitRewards = false`, zero boss accumulation.
   - If `hit.attackStartedAt ~= nil and state.reflectStartedAt ~= nil and hit.attackStartedAt < state.reflectStartedAt`: **excluded from reflect** (`reflectedDamage = 0`, attacks started before Reflect warning are NOT reflected!).
   - Otherwise, if `hit.attackSerial ~= nil`: reflect **at most once per `attackSerial`** (`nextState.reflectedAttackSerials[attackSerial] = true`), setting `reflectedDamage = nonNegative(hit.damage) * reflectRatio`. (If `attackSerial == nil`, reflect once.)
4. **`HyperArmor`**:
   - Full `1.0x` damage and full stun/knockdown/partBreak accumulation & triggers, but **suppresses normal `Flinch` (`triggeredFlinch = false`)**.
5. **`SuperArmorHard`**:
   - Applies damage (`* superArmorHardDmgMult`, default `0.85`).
   - Accumulates stun/knockdown/partBreak normally; if any threshold is crossed during `SuperArmorHard`, **do NOT interrupt the active pattern** — instead record highest-priority `nextState.pendingStatusBreak` (`Knockdown > Stun > PartBreak`) and keep threshold crossed cleanly.
   - On the **first valid hit after `SuperArmorHard` ends** (when `resolveDamageState` is `"Vulnerable"`, `"HyperArmor"`, or `"GroggyExpose"`), fire the queued `pendingStatusBreak` immediately (respecting priority `Dead > Knockdown > Stun > PartBreak`) and clear `pendingStatusBreak = nil`!
   - Also suppresses normal `Flinch`.
6. **`GroggyExpose`**:
   - Applies `1.25x` damage and `1.5x` stun accumulation. If `triggeredStun` fires, opens single `Stunned` state (never double-rewards with `PartBreak` or `Flinch`).
7. **Simultaneous Kill + Tail Part Break**:
   - Preserves existing behavior where killing blow that also crosses `part.threshold` sets `bossKilled = true`, `brokenPartId`, and `bonusDrop` once (no double grant).

## 4. Edge Cases
1. `BossPatternStageRules.validateGeometry` rejects unknown shape strings (`"Triangle"`, `""`, `nil`), `Donut` with `innerRadius >= outerRadius`, and `NaN`/`math.huge`.
2. `BossPatternStageRules.isSweptRingHit` catches a player running directly into an expanding ring (`prevDist = 20, nextDist = 14` while `prevRingR = 14, nextRingR = 18`) even at large `dt = 0.1s`, and misses cleanly when `footY - floorY >= waveHeight`.
3. `BossHazardRules.reserveGroup` with 23 existing hazards and a 2-spec `(SafeArea + AoE)` group returns `false` and leaves all 23 hazards untouched (never spawns AoE without SafeArea).
4. `BossCombatFSM` `Reflect` with multi-hit attack (`attackSerial = 7`, hits 1..3): hit 1 reflects once, hits 2 & 3 return `reflectedDamage = 0`; an attack with `attackStartedAt < reflectStartedAt` returns `reflectedDamage = 0`.
5. `BossCombatFSM` `SuperArmorHard` crossing `stunThreshold` does not cancel active pattern; next hit after entering `Recovery` (`Vulnerable`) triggers `Stunned` immediately even with `1` damage.
6. Different `dt` step sizes (`0.05s` vs `0.016s`) over the same pattern timeline emit identical `HitStart`/`HitEnd` event counts, including when Enrage `40%` triggers mid-cast.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/BossPatternStageRules.spec.luau` covers all 9 shapes, strict unknown-shape rejection, legacy 4-pattern parity with `DungeonLayoutRules.isPointInTelegraph`, `updateAimBeforeLock` lock freeze, swept jump-ring opposite-direction motion + jump clearance, and stale packet checks.
- [ ] `tests/unit/BossHazardRules.spec.luau` covers `Instant`, `Swept`, `Periodic`, same-tick `dedupeGroup` merging, `MAX_HAZARDS = 24` atomic safe-area-first reservation, `cancelUnfired` vs `persistOnCancel`, and `resetForEncounter`.
- [ ] `tests/unit/BossCombatFSM.spec.luau`, `tests/sim/BossTimelines.spec.luau`, and `tests/sim/BossPartCombatSim.spec.luau` verify all 6 `BossDamageState` modes, `pendingStatusBreak`, `Reflect` 1-per-`attackSerial` & pre-reflect exclusion, `grantHitRewards == false` on `Invulnerable`/`Reflect`, simultaneous kill + tail break, and multi-`dt` timeline consistency.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-167.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-167.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
