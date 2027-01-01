# TASK-302: G07 Cheat Day Pure State Machine, Triangular Food Placement, Simultaneous Pickup Tie-Breaker, Player Buff Rules, Scheduler Expansion & Deterministic Tests

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(pure-Luau G07 state machine, 3-dish triangular placement solver, deterministic player-priority & distance/userId simultaneous pickup resolver, player Cheat Day heal/ATK buff helpers, boss eat -> belly slam -> tantrum knockdown FSM incorporating `TASK-301`'s measured B13/B15 constants, scheduler expansion to 7 patterns `{ "G02", "G03", "G01", "G04", "G06", "G05", "G07" }`, `ConstDataSheet.xlsx` sync via `DungeonTableLoader`, and deterministic Lune unit/simulation tests)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (PASS 1416/1416 tests; filtered BossGymComedy 145/145)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Extend `BossGymComedyRules.luau` with the 100% pure-Luau **G07: Cheat Day (`음식 쟁탈전`)** 3-dish triangular placement solver, deterministic simultaneous pickup resolver (player priority over boss; distance -> `userId` tie-break across party members so no dish is ever double-claimed), player heal & stackable ATK buff rules, boss eat -> belly slam (`Boss_Common_LeapSlam` ×2.20) & 3/3 all-stolen tantrum (`Boss_Common_Knockdown_Flail_Loop` -> `5.0s` `GroggyExpose`) FSM using `TASK-301`'s measured constants; expand B13/B15 scheduling to `{ "G02", "G03", "G01", "G04", "G06", "G05", "G07" }`; append 8 `BossG07*` rows to `ConstDataSheet.xlsx` and wire `DungeonTableLoader.luau`; and verify all party-spread, tie-break, and B13/B15 timelines via deterministic Lune unit & simulation tests.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` *(extend pure rules with G07 types, measured `TASK-301` constants, tantrum downward trim & food scale/prefab helpers, 3-dish triangular placement solver, simultaneous pickup tie-breaker, belly-slam hit evaluator, player Cheat Day buff helpers, G07 FSM, `ActiveComedyState` union, and `{ "G02", "G03", "G01", "G04", "G06", "G05", "G07" }` pilot candidate pool — zero Roblox engine globals)*
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` *(append 8 `BossG07*` tuning rows, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` to regenerate `ConstDataSheet.txt` — NEVER hand-edit `.txt`)*
- `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau` *(add the 8 `BossG07*` defaults to `DEFAULT_CONSTS` and pass them into `BossGymComedyRules.resolveConfig(...)`)*
- `tests/unit/BossGymComedyDomain.spec.luau` *(ONLY update the 10 existing `candidateRoll` lines so G04/G06/G05 keep their exact indices when the pilot pool expands from 6 to 7 candidates: lines `1039, 1130, 1227, 1269` change `0.58` -> `0.50`; lines `1299, 1426, 1467, 1508` change `0.75` -> `0.64`; lines `1535, 1607` change `0.92` -> `0.78`. Make ZERO other changes to this file)*
- `tests/unit/BossGymComedyRules.spec.luau` *(update B13/B15 pool tests for `{ "G02", "G03", "G01", "G04", "G06", "G05", "G07" }` + add exhaustive G07 unit tests covering: measured `TASK-301` constants & tantrum trims, 3-dish triangular placement solver avoiding doorways/B13 braziers/all-blocked `nil`, simultaneous pickup tie-breaks (player vs boss same-frame -> player wins; 2 players equidistant -> lowest `userId` wins; closer player wins; dead player ignored; zero double-claims), boss stolen-pause & retarget, boss eat -> belly slam (`impactNormalized = 0.45454545` once) -> race resume -> `Exhausted` -> `Resolved_Fed`, 3/3 all-stolen -> `Tantrum` -> `Resolved_TantrumDown` (`5.0s`), race timeout behavior, player Cheat Day buff stacking (`1 -> 2` cap, duration refresh, expiry), `evaluateCheatDayBellySlamHit`, Tail-break & abort cancellations across all subPhases, NaN/Inf guards, and `BossG07*` const loading)*
- `tests/sim/BossGymComedy.spec.luau` *(add deterministic B13/B15 G07 simulations: 4-player party spread claiming all 3 dishes -> `Tantrum` -> `5.0s` `GroggyExpose`, boss eating 1+ dishes -> `BellySlam` -> `Exhausted` -> `Resolved_Fed`, Tail-break cancellation mid-race/mid-tantrum, and 7-candidate encounter scheduling respecting `maxPerEncounter = 3` and `40s` cooldown)*

### Out of Scope (Do NOT touch)
- `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `BossCombatFSM.luau`, `BossPoseRules.luau`, `CheatRules.luau`, `CheatRuntimeAdapter.luau` (`TASK-303`, owned by Antigravity `Gemini Neon`)
- Client HUD, localization (`WildHunter.csv`), VFX, SFX (`SoundDataSheet.xlsx`), `BossGymComedyVfx.luau`, `DungeonHudController.client.luau`, `BossTelegraphController.luau`, `BossCutsceneDriver.luau`, `CheatController.client.luau` (`TASK-304`, owned by Cursor `Grok 4.7 High`)
- `BossClipTimingConfig.luau` *(all G07 clips are already registered)*
- Any lobby / Pen / CompanionGradeVisual / Environment files
- Roblox Studio prefabs or `src/ReplicatedStorage/Animations/Boss.model.json` (`TASK-301` already DONE) or `default.project.json`

## 3. Reference
- Measured Studio constants, dish extents, `tantrumDownwardTrim`, `−90°` face-down tantrum & groggy hip compensation, and belly-slam/eat timings: `docs/tasks/TASK-301.md` (`## Delivery Record`)
- Design rules: `docs/BOSS_GYM_COMEDY_PLAN.md` (Section 2 `전투 시간과 발동 규칙`, Section 4 `G07 Cheat Day`)
- Existing G02/G03/G01/G04/G06/G05 pure rules: `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau`

## 4. Specification & Data Contracts

### A. Measured Constants from `TASK-301` Delivery Record
- **Verified Native Clips (`HasARD = true` on B13 & B15)**:
  - `CHEAT_DAY_TANTRUM_CLIP_NAME = "Boss_Common_Knockdown_Flail_Loop"` (`lengthSec = 0.800`, looped; face-down local X `-90°`)
  - `CHEAT_DAY_TANTRUM_GROGGY_CROSSFADE_SEC = 0.35`
  - `CHEAT_DAY_BELLY_SLAM_CLIP_NAME = "Boss_Common_LeapSlam"` (`speedMult = 2.20`, `castSec = 1.250`, `impactNormalized = 1.25 / 2.75 = 0.45454545`)
  - `CHEAT_DAY_BOSS_EAT_CLIP_NAME = "Boss_Gym_Comedy_ProteinDrink"` (`speedMult = 2.10`, `eatSec = 0.857`, 1 cycle)
- **Dish Prefabs, Scale & Arena Geometry (`TASK-301` Delivery Record)**:
  - `CHEAT_DAY_FOOD_SCALE = 1.20`
  - `CHEAT_DAY_FOOD_DIST_RATIO = 34 / 75` *(34 studs on R = 75 arena; 0° / 120° / 240° triangular spread)*
  - `CHEAT_DAY_PICKUP_RADIUS = 5.5` *(world studs)*
  - Dish slots (`1..3`):
    1. `"Burger"` -> `"G07CheatBurger"`
    2. `"Pizza"` -> `"G07CheatPizza"`
    3. `"Chicken"` -> `"G07CheatChicken"`
  - Tantrum face-down floor trim (`getCheatDayTantrumDownwardTrim(monsterId)`):
    - B13 (`monsterId == 113`): `8.469599`
    - B15 (`monsterId == 115`): `5.913044`
    - Fallback: `7.20`

### B. `BossGymComedyRules.luau` Extended Types & API
Preserve ALL existing G02, G03, G01, G04, G06, and G05 exported types, constants, and function signatures with 100% backward compatibility.

```luau
export type ComedyPatternId = "G02" | "G03" | "G01" | "G04" | "G06" | "G05" | "G07"

-- Extend ComedyConfig with 15 G07 fields (keeping all existing fields intact):
export type ComedyConfig = {
	-- existing G02/G03/G01/G04/G06/G05/shared fields ...
	g07DropSec: number,                -- default 0.85 (3-dish drop-in telegraph beat)
	g07RaceTimeoutSec: number,         -- default 14.0 (overall FoodRace time limit)
	g07PickupRadius: number,           -- default 5.5 (world studs pickup radius)
	g07BossStolenPauseSec: number,     -- default 0.35 (brief boss flinch when targeted dish is stolen)
	g07BossEatSec: number,             -- default 0.857 (ProteinDrink x2.10 single cycle)
	g07BellySlamSec: number,           -- default 1.25 (LeapSlam x2.20 cast duration)
	g07BellySlamRadius: number,        -- default 24.0 (belly slam shockwave radius in studs)
	g07BellySlamDamageMult: number,    -- default 1.15 (belly slam damage multiplier)
	g07PlayerHealRatio: number,        -- default 0.25 (instant HP heal ratio per claimed dish)
	g07PlayerAtkBonusPerStack: number, -- default 0.25 (+25% ATK per stack)
	g07PlayerBuffMaxStacks: number,    -- default 2 (max +50% ATK)
	g07PlayerBuffDurationSec: number,  -- default 10.0 (buff duration, refreshed on re-claim)
	g07TantrumSec: number,             -- default 1.60 (2 full 0.80s flail cycles before GroggyExpose)
	g07TantrumDownSec: number,         -- default 5.00 (GroggyExpose knockdown duration after 3/3 tantrum)
	g07ExhaustedSec: number,           -- default 1.80 (brief full-belly rest if boss ate >= 1 dish or race timed out)
}

export type CheatDayFoodKind = "Burger" | "Pizza" | "Chicken"
export type CheatDayClaimer = "None" | "Player" | "Boss"

export type CheatDayFoodSpawn = {
	slotIndex: number, -- 1..3
	kind: CheatDayFoodKind,
	prefabName: string,
	x: number,
	z: number,
}

export type CheatDayFoodSlot = {
	slotIndex: number, -- 1..3
	kind: CheatDayFoodKind,
	prefabName: string,
	x: number,
	z: number,
	claimedBy: CheatDayClaimer,
	claimedByUserId: number?,
}

export type CheatDayPlacementContext = {
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	bossX: number,
	bossZ: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?,
	baseAngleRad: number?,
}

export type CheatDayPlacement = {
	foodScale: number,
	pickupRadius: number,
	foods: { CheatDayFoodSpawn },
}

export type CheatDayPlayerSample = {
	userId: number,
	x: number,
	z: number,
	alive: boolean?, -- nil treated as true
}

export type CheatDayBuffState = {
	stacks: number,
	atkBonus: number,
	atkMult: number,
	expiresAt: number,
}

export type G07SubPhase =
	"FoodDrop"
	| "FoodRace"
	| "BossEat"
	| "BellySlam"
	| "Tantrum"
	| "Exhausted"
	| "Resolved_TantrumDown"
	| "Resolved_Fed"
	| "Cancelled_TailBroken"
	| "Cancelled_Aborted"

export type G07StepEventKind =
	"CheatDayRaceStarted"
	| "CheatDayPlayerClaimed"
	| "CheatDayBossRetargeted"
	| "CheatDayBossClaimed"
	| "CheatDayBellySlamStarted"
	| "CheatDayBellySlamImpact"
	| "CheatDayRaceResumed"
	| "CheatDayTantrumStarted"
	| "CheatDayTantrumKnockdown"
	| "CheatDayExhausted"
	| "CheatDayCompleted"

export type G07StepEvent = {
	kind: G07StepEventKind,
	slotIndex: number?,
	foodKind: CheatDayFoodKind?,
	userId: number?,
	x: number?,
	z: number?,
	radius: number?,
	targetSlotIndex: number?,
}

export type CheatDayState = {
	patternId: "G07",
	instanceId: number,
	subPhase: G07SubPhase,
	startedAt: number,
	subPhaseElapsed: number,
	raceElapsed: number,
	monsterId: number,
	foodScale: number,
	pickupRadius: number,
	foods: { CheatDayFoodSlot },
	targetSlotIndex: number?,       -- current food slot boss is chasing during FoodRace
	activeEatSlotIndex: number?,    -- slot boss is eating during BossEat
	bossStolenPauseRemaining: number,
	playerClaimedCount: number,     -- 0..3
	bossClaimedCount: number,       -- 0..3
	bellySlamCount: number,
	bellySlamImpactFired: boolean,
	bellySlamOriginX: number,
	bellySlamOriginZ: number,
	bellySlamRadius: number,
	bellySlamDamageMult: number,
	resolved: boolean,
	grantTantrumDownReward: boolean,
	downDurationSec: number,
}

export type ActiveComedyState =
	MirrorState
	| SquatState
	| ProteinState
	| KettlebellState
	| TreadmillState
	| PushUpState
	| CheatDayState

-- New Pure API (never mutates caller inputs; returns fresh copies)
function BossGymComedyRules.getCheatDayTantrumDownwardTrim(monsterId: number?): number
function BossGymComedyRules.getCheatDayFoodPrefabName(kind: CheatDayFoodKind): string
function BossGymComedyRules.resolveCheatDayPlacement(
	ctx: CheatDayPlacementContext,
	config: ComedyConfig?
): CheatDayPlacement?
function BossGymComedyRules.evaluateCheatDayBellySlamHit(
	originX: number,
	originZ: number,
	radius: number,
	targetX: number,
	targetZ: number
): boolean
function BossGymComedyRules.grantCheatDayBuff(
	current: CheatDayBuffState?,
	now: number,
	config: ComedyConfig?
): CheatDayBuffState
function BossGymComedyRules.getCheatDayBuffAtkMult(buff: CheatDayBuffState?, now: number): number
function BossGymComedyRules.stepCheatDayBuff(
	buff: CheatDayBuffState?,
	now: number
): (CheatDayBuffState?, boolean) -- (nextBuffOrNil, expiredNow)
function BossGymComedyRules.createCheatDayState(
	instanceId: number,
	placement: CheatDayPlacement,
	monsterId: number,
	startedAt: number,
	config: ComedyConfig?
): CheatDayState
function BossGymComedyRules.stepCheatDay(
	state: CheatDayState,
	dt: number,
	bossX: number,
	bossZ: number,
	players: { CheatDayPlayerSample }?,
	config: ComedyConfig?
): (CheatDayState, { G07StepEvent })
function BossGymComedyRules.onCheatDayBossTailBroken(state: CheatDayState): (CheatDayState, boolean)
function BossGymComedyRules.cancelCheatDay(state: CheatDayState): CheatDayState
```

### C. Rules & Edge Cases
1. **Candidate Pool & Selection**:
   - `getCandidatePool(113)` and `getCandidatePool(115)` return `{ "G02", "G03", "G01", "G04", "G06", "G05", "G07" }`. Any other `monsterId` (or NaN/Inf) returns `{}`.
   - `maxPerEncounter = 3` remains unchanged (each B13/B15 fight picks up to 3 distinct patterns out of the 7 candidates with `40s` cooldown and zero repeats).
   - `trySelectComedy` preserves exact nil-default ordering (`"G02"` -> `"G03"` -> `"G01"` -> `"G04"` -> `"G06"` -> `"G05"` -> `"G07"`) and finite `candidateRoll` indexing across remaining unused candidates (`math.floor(roll * count) + 1`).
2. **Triangular 3-Food Placement Solver (`resolveCheatDayPlacement`)**:
   - Reject (`return nil`) if `arenaRadius <= 0` or any core coordinate is non-finite.
   - `dist = arenaRadius * (34 / 75)` (34 studs on R=75). Require `dist + 6.0 <= arenaRadius` (otherwise clamp `dist = math.max(8, arenaRadius - 8)` if `arenaRadius >= 16`, else `return nil`).
   - Probes 12 base rotations (`baseAngleRad + i * (2*pi / 12)`, `i = 0..11`). For each rotation, constructs 3 dish positions at `angle + 0°`, `angle + 120°`, `angle + 240°` (`Burger`, `Pizza`, `Chicken`).
   - Reject a rotation if ANY of the 3 dishes is within `(doorway.widthStuds or 16) * 0.5 + 10` of any doorway, OR within `math.max(0, circle.radius) + 10` of any forbidden circle (e.g. B13 braziers).
   - Among valid rotations, pick the one maximizing the minimum clearance to doorways/forbidden circles (preferring `minDist(boss, dish) >= 12` so boss does not insta-claim on frame 0; deterministic lowest-index tie-break). Return `nil` if zero rotations are valid.
3. **Deterministic Simultaneous Pickup & State Machine (`stepCheatDay`)**:
   - Non-positive / non-finite `dt` or `resolved == true`: no-op returning `(copy, {})`.
   - `FoodDrop`: advance `subPhaseElapsed += dt`; when `subPhaseElapsed >= g07DropSec` (`0.85s`) -> transition to `FoodRace` (`subPhaseElapsed = 0`, pick `targetSlotIndex` = nearest unclaimed dish to `(bossX, bossZ)` with lowest `slotIndex` tie-break, emit `{ kind = "CheatDayRaceStarted", targetSlotIndex = targetSlotIndex }`).
   - `FoodRace`:
     - Advance `subPhaseElapsed += dt` and `raceElapsed += dt`.
     - Decrement `bossStolenPauseRemaining = math.max(0, bossStolenPauseRemaining - dt)`.
     - **Step 1 — Player-Priority Simultaneous Pickup Check**:
       - Iterate `slotIndex = 1..3` for every unclaimed dish (`claimedBy == "None"`).
       - Find all valid players in `players` (`alive ~= false`, finite `userId`, finite `x`, `z`) with `distSq(player, dish) <= pickupRadius * pickupRadius`.
       - If any match: choose the single winner with **smallest `distSq`**, tie-broken deterministically by **smallest `userId`** (never double-claim!).
       - Mark `dish.claimedBy = "Player"`, `dish.claimedByUserId = winner.userId`, `playerClaimedCount += 1`, emit `{ kind = "CheatDayPlayerClaimed", slotIndex = dish.slotIndex, foodKind = dish.kind, userId = winner.userId, x = dish.x, z = dish.z }`.
       - If `targetSlotIndex == dish.slotIndex`: set `bossStolenPauseRemaining = active.g07BossStolenPauseSec` (`0.35s`) and clear `targetSlotIndex = nil`.
     - **Step 2 — Check Remaining Dishes After Player Claims**:
       - Count unclaimed dishes. If `remaining == 0`:
         - If `bossClaimedCount == 0` (players stole ALL 3 dishes!): transition to `Tantrum` (`subPhaseElapsed = 0`, `targetSlotIndex = nil`, emit `{ kind = "CheatDayTantrumStarted" }`) and return immediately.
         - Else (`bossClaimedCount >= 1`): transition to `Exhausted` (`subPhaseElapsed = 0`, `targetSlotIndex = nil`, emit `{ kind = "CheatDayExhausted" }`) and return immediately.
     - **Step 3 — Boss Retarget (if targeted dish was stolen)**:
       - If `targetSlotIndex == nil` or that slot is already claimed: pick nearest unclaimed dish to `(bossX, bossZ)` (lowest `slotIndex` tie-break) and emit `{ kind = "CheatDayBossRetargeted", targetSlotIndex = nextTarget }`.
     - **Step 4 — Boss Pickup Check (only when `bossStolenPauseRemaining <= 0` and finite `bossX, bossZ`)**:
       - Find nearest unclaimed dish within `pickupRadius` (`distSq(boss, dish) <= pickupRadius * pickupRadius`, lowest `slotIndex` tie-break).
       - If found: mark `dish.claimedBy = "Boss"`, `bossClaimedCount += 1`, `activeEatSlotIndex = dish.slotIndex`, `targetSlotIndex = nil`, transition to `BossEat` (`subPhaseElapsed = 0`), emit `{ kind = "CheatDayBossClaimed", slotIndex = dish.slotIndex, foodKind = dish.kind, x = dish.x, z = dish.z }`, and return immediately (max 1 dish claimed by boss per step).
     - **Step 5 — Race Timeout Check**:
       - If `raceElapsed >= active.g07RaceTimeoutSec` (`14.0s`): transition to `Exhausted` (`subPhaseElapsed = 0`, `targetSlotIndex = nil`, emit `{ kind = "CheatDayExhausted" }`).
   - `BossEat`:
     - Advance `subPhaseElapsed += dt`. When `subPhaseElapsed >= active.g07BossEatSec` (`0.857s`):
       - Transition to `BellySlam` (`subPhaseElapsed = 0`, `bellySlamImpactFired = false`, `bellySlamOriginX = finiteOr(bossX, 0)`, `bellySlamOriginZ = finiteOr(bossZ, 0)`, `activeEatSlotIndex = nil`), emit `{ kind = "CheatDayBellySlamStarted", x = bellySlamOriginX, z = bellySlamOriginZ, radius = bellySlamRadius }`.
   - `BellySlam`:
     - Advance `subPhaseElapsed += dt`.
     - `norm = subPhaseElapsed / math.max(0.05, active.g07BellySlamSec)`.
     - If `not bellySlamImpactFired` and `norm >= CHEAT_DAY_BELLY_SLAM_IMPACT_NORMALIZED` (`1.25 / 2.75 = 0.45454545`): set `bellySlamImpactFired = true`, `bellySlamCount += 1`, emit `{ kind = "CheatDayBellySlamImpact", x = bellySlamOriginX, z = bellySlamOriginZ, radius = bellySlamRadius }`. (Guaranteed AT MOST ONCE per belly slam.)
     - When `subPhaseElapsed >= active.g07BellySlamSec` (`1.25s`):
       - If any unclaimed dish remains AND `raceElapsed < active.g07RaceTimeoutSec`: transition back to `FoodRace` (`subPhaseElapsed = 0`, pick nearest unclaimed `targetSlotIndex`, emit `{ kind = "CheatDayRaceResumed", targetSlotIndex = targetSlotIndex }`).
       - Else: transition to `Exhausted` (`subPhaseElapsed = 0`, emit `{ kind = "CheatDayExhausted" }`).
   - `Tantrum`:
     - Advance `subPhaseElapsed += dt`. When `subPhaseElapsed >= active.g07TantrumSec` (`1.60s`):
       - Transition to `Resolved_TantrumDown` (`resolved = true`, `grantTantrumDownReward = true`, `downDurationSec = active.g07TantrumDownSec` (`5.0s`), emit `{ kind = "CheatDayTantrumKnockdown" }`).
   - `Exhausted`:
     - Advance `subPhaseElapsed += dt`. When `subPhaseElapsed >= active.g07ExhaustedSec` (`1.80s`):
       - Transition to `Resolved_Fed` (`resolved = true`, `grantTantrumDownReward = false`, `downDurationSec = 0`, emit `{ kind = "CheatDayCompleted" }`).
4. **Cancellation Priority**:
   - `onCheatDayBossTailBroken(state)`: if `resolved == false` (any active subPhase including `FoodRace`, `BossEat`, `BellySlam`, `Tantrum`, `Exhausted`), transition to `"Cancelled_TailBroken"`, `resolved = true`, `grantTantrumDownReward = false`, `downDurationSec = 0`, return `(nextState, true)`.
   - `cancelCheatDay(state)`: if `resolved == false`, transition to `"Cancelled_Aborted"`, `resolved = true`, `grantTantrumDownReward = false`, `downDurationSec = 0`.
5. **Player Cheat Day Buff Helpers**:
   - `grantCheatDayBuff(current, now, config)`: if `current ~= nil` and `now < current.expiresAt`, `stacks = math.min(maxStacks, current.stacks + 1)`, else `stacks = 1`; `atkBonus = stacks * atkBonusPerStack`; `atkMult = 1 + atkBonus`; `expiresAt = finiteOr(now, 0) + durationSec`.
   - `getCheatDayBuffAtkMult(buff, now)`: returns `buff.atkMult` when `buff ~= nil` and `isFinite(now)` and `now < buff.expiresAt`, else `1.0`.
   - `stepCheatDayBuff(buff, now)`: returns `(nil, true)` if `buff ~= nil` and `now >= buff.expiresAt`, `(copy, false)` if active, `(nil, false)` if `buff == nil`.
6. **Belly Slam Hit Evaluator (`evaluateCheatDayBellySlamHit`)**:
   - Return `false` if any argument is non-finite or `radius <= 0`.
   - Return `(targetX - originX)^2 + (targetZ - originZ)^2 <= radius * radius`.
7. **`ConstDataSheet.xlsx` & `DungeonTableLoader.luau`**:
   - Append these 8 rows to `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` (then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`):

| Key | Value | Type | Desc |
|---|---:|---|---|
| `BossG07RaceTimeoutSec` | `14` | `number` | G07 Cheat Day food race timeout in seconds |
| `BossG07PickupRadius` | `5.5` | `number` | G07 Cheat Day dish pickup radius in world studs |
| `BossG07BellySlamRadius` | `24` | `number` | G07 belly slam shockwave radius in studs after boss eats a dish |
| `BossG07BellySlamDamageMult` | `1.15` | `number` | G07 belly slam shockwave damage multiplier |
| `BossG07PlayerHealRatio` | `0.25` | `number` | G07 instant player HP heal ratio per claimed dish |
| `BossG07PlayerAtkBonusPerStack` | `0.25` | `number` | G07 player ATK bonus per claimed dish stack |
| `BossG07PlayerBuffDurationSec` | `10` | `number` | G07 player Cheat Day ATK buff duration in seconds |
| `BossG07TantrumDownSec` | `5` | `number` | G07 boss knockdown GroggyExpose duration after 3/3 all-stolen tantrum |

   - Wire all 8 defaults into `DungeonTableLoader.luau` (`DEFAULT_CONSTS` + `BossGymComedyRules.resolveConfig({...})`).

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/BossGymComedyRules.spec.luau` verifies: B13/B15 pool `{ "G02", "G03", "G01", "G04", "G06", "G05", "G07" }`, deterministic `candidateRoll` & nil-default ordering across 7 patterns with `maxPerEncounter = 3`, measured `TASK-301` constants (`foodScale = 1.20`, `pickupRadius = 5.5`, `B13 tantrumDownwardTrim = 8.469599`, `B15 = 5.913044`, `impactNormalized = 1.25 / 2.75`), 3-dish triangular placement solver (doorways, B13 braziers, all-blocked `nil`), simultaneous pickup tie-breaks (player > boss same-frame, closer player wins, equidistant lowest `userId` wins, dead player ignored, zero double-claims), boss stolen pause & retarget, boss eat -> belly slam (single impact) -> race resume -> `Exhausted` -> `Resolved_Fed`, 3/3 all-stolen -> `Tantrum` -> `Resolved_TantrumDown` (`5.0s`), race timeout, player buff stacking/refresh/expiry, `evaluateCheatDayBellySlamHit`, Tail-break & abort cancellations across all subPhases, NaN/Inf guards, and `DungeonTableLoader` `BossG07*` const loading.
- [ ] `tests/sim/BossGymComedy.spec.luau` deterministically simulates: B13/B15 4-player party spread claiming all 3 dishes -> `Tantrum` -> `5.0s` `GroggyExpose`, boss eating 1+ dishes -> `BellySlam` -> `Exhausted` -> `Resolved_Fed`, Tail-break cancellation mid-race & mid-tantrum, and 7-candidate pool scheduling respecting `maxPerEncounter = 3` and `40s` cooldown.
- [ ] `tests/unit/BossGymComedyDomain.spec.luau` passes cleanly with ONLY the 10 `candidateRoll` lines updated (`1039, 1130, 1227, 1269`: `0.58 -> 0.50`; `1299, 1426, 1467, 1508`: `0.75 -> 0.64`; `1535, 1607`: `0.92 -> 0.78`).
- [ ] Zero Roblox engine globals inside `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` ran cleanly after editing `ConstDataSheet.xlsx`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-301.md (Delivery Record) and docs/tasks/TASK-302.md, and implement strictly within TASK-302's Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (especially DungeonRuntimeDomain, DungeonRuntimeAdapter, BossCombatFSM, BossPoseRules, CheatRules, BossClipTimingConfig, client UI/VFX, Boss.model.json, or any lobby/Pen files). In tests/unit/BossGymComedyDomain.spec.luau, ONLY update the 10 `candidateRoll` lines (1039, 1130, 1227, 1269: 0.58 -> 0.50; 1299, 1426, 1467, 1508: 0.75 -> 0.64; 1535, 1607: 0.92 -> 0.78).
Edit ConstDataSheet.xlsx (never hand-edit ConstDataSheet.txt) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossGymComedy -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-302.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
