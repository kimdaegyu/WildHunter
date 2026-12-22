# TASK-164: Disable Pen Companion-to-Companion Collision, Add Patrol Lane Spread, and Stagger Initial Workout Start (1–15s + 6s Approach)

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE (866/866 tests, 95 files)
- **Pillar**: Idle

## 1. Goal
Eliminate Pen companion movement deadlocks and simultaneous initial workout starts by:
1. Temporarily disabling companion-to-companion/zone collision pushing in `PenWorkoutDriver` behind a clean toggle (`ENABLE_COMPANION_COLLISION = false`, preserving `PenCollisionRules` intact) and giving each companion a subtle deterministic patrol lane offset (`±1.8` studs) so resting companions glide smoothly clockwise without stacking or getting stuck.
2. Staggering initial workout readiness across **1–15 seconds** via stratified random delays when companions first appear in the Pen (so they stroll along the clockwise patrol loop before starting workouts one by one), and shortening `Rules.approach` from `16s` to `6s` so companions do not stand idle for long after reaching a nearby station.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/PenWorkoutRules.luau` — Set `Rules.approach = 6`, add constants `INITIAL_STAGGER_MIN_SEC = 1`, `INITIAL_STAGGER_MAX_SEC = 15`, `PATROL_LANE_OFFSET_MAX = 1.8`, and pure functions `computeInitialDelays`, `laneOffsetForKey`, and `computeLaneTrack`.
- `src/ServerScriptService/Server/Adapters/PenWorkoutAdapter.luau` — Stamp stratified `1–15s` initial `GymReady` delays onto any Boss companion token whose `GymReady` attribute is `nil` instead of launching all loaded companions on the first tick.
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/PenWorkoutDriver.luau` — Add `ENABLE_COMPANION_COLLISION = false` toggle (skipping `Collision.resolveSmooth` and `Collision.steerTarget` while off, keeping `Pen.stepWanderAgent` wall clamping and `fixed` station pinning), apply per-companion deterministic lane offset via `Rules.computeLaneTrack` during clockwise rest patrol, and tune approach speed clamp for `6s` approach.
- `tests/unit/PenWorkoutRules.spec.luau` — Add unit tests for `Rules.approach == 6`, `computeInitialDelays` (stratified coverage in `[1, 15]`, count 0/1/N, edge/NaN rolls), `laneOffsetForKey` (deterministic, bounded in `[-1.8, 1.8]`), and `computeLaneTrack` (offset bounds, clockwise sampling, non-negative perimeter).

### Out of Scope (Do NOT touch)
- `src/ReplicatedStorage/Shared/Rules/PenCollisionRules.luau` and `tests/unit/PenCollisionRules.spec.luau` (keep existing collision rules & tests completely intact for future re-enablement).
- `src/ReplicatedStorage/Shared/Rules/LobbyLayoutRules.luau`, `PenWorldRules.luau`, or any Excel/CSV/DataStore/UI files.
- `docs/HANDOFF.md`.

## 3. Specification & Data Contracts

### 3.1 `PenWorkoutRules.luau` (100% Pure Luau)
Update / add:
```luau
Rules.approach = 6
Rules.INITIAL_STAGGER_MIN_SEC = 1
Rules.INITIAL_STAGGER_MAX_SEC = 15
Rules.PATROL_LANE_OFFSET_MAX = 1.8
```

1. **`Rules.computeInitialDelays(count: number, rng: () -> number): { number }`**
   - If `count` is not a finite number or `count < 1`, return `{}`.
   - `local n = math.floor(count)`
   - `local lo = Rules.INITIAL_STAGGER_MIN_SEC` (`1`), `local hi = Rules.INITIAL_STAGGER_MAX_SEC` (`15`), `local span = hi - lo` (`14`).
   - If `n == 1`: return `{ lo + sanitizeRoll(rng()) * span }`.
   - For `n >= 2`:
     - Stratified buckets: `local bucket = span / n`.
     - For `i = 1, n`: `delays[i] = lo + (i - 1) * bucket + sanitizeRoll(rng()) * bucket` (guarantees every delay is strictly inside `[1, 15]` and evenly spread across the full window without clumping).
     - Fisher-Yates shuffle `delays` using `sanitizeRoll(rng())` so slot order is randomized.
     - Return `delays`.
2. **`Rules.laneOffsetForKey(key: string?): number`**
   - If `type(key) ~= "string" or key == ""`, return `0`.
   - Compute a deterministic hash over bytes of `key` (e.g. `h = (h * 131 + string.byte(key, i)) % 65521`), normalize `unit = h / 65520` (`[0, 1]`), and map linearly to `[-Rules.PATROL_LANE_OFFSET_MAX, Rules.PATROL_LANE_OFFSET_MAX]`: `(unit * 2 - 1) * Rules.PATROL_LANE_OFFSET_MAX`.
3. **`Rules.computeLaneTrack(baseTrack: PatrolTrack, laneOffset: number?): PatrolTrack`**
   - If `type(baseTrack) ~= "table"`, fall back to `Rules.buildPatrolTrack(50, 130)`.
   - Clamp `offset` (non-finite → `0`) to `[-Rules.PATROL_LANE_OFFSET_MAX, Rules.PATROL_LANE_OFFSET_MAX]`.
   - `local laneHalfX = math.max(1.5, baseTrack.laneHalfX + offset)`
   - `local trackHalfZ = math.max(laneHalfX, baseTrack.trackHalfZ + offset)`
   - `local straightZ = math.max(0, trackHalfZ - laneHalfX)`
   - `local perimeter = 4 * straightZ + 2 * math.pi * laneHalfX`
   - Return `{ laneHalfX = laneHalfX, trackHalfZ = trackHalfZ, straightZ = straightZ, perimeter = perimeter }`.

### 3.2 `PenWorkoutAdapter.luau`
In `Adapter.step(plot, rng)`:
- While iterating Boss companion tokens in `IdleDynamic`:
  - Existing active `GymPoint` validation / occupancy check stays unchanged.
  - When `point == nil`:
    - Read `local gymReady = part:GetAttribute("GymReady")`.
    - If `not isFiniteNumber(gymReady)` (first time seen after join/load/spawn):
      - Collect `part` into `uninitialized: { BasePart }` (do NOT add to `ready` on this tick).
    - Else if `now >= gymReady`:
      - Add `part` to `ready`.
- After the loop, if `#uninitialized > 0`:
  - Call `local delays = Rules.computeInitialDelays(#uninitialized, function() return rng:NextNumber() end)`.
  - For each `index, part in uninitialized`:
    - `local hatchedAt = part:GetAttribute("HatchedAt")`
    - `local hatchFloor = if isFiniteNumber(hatchedAt) and hatchedAt > 0 then hatchedAt + 5 else 0`
    - `part:SetAttribute("GymReady", math.max(now + delays[index], hatchFloor))`
  - Result: Every freshly loaded companion patrols clockwise for a staggered `1–15s` delay before starting its first workout, while newly hatched companions still respect `HatchedAt + 5`.

### 3.3 `PenWorkoutDriver.luau`
- Add `local ENABLE_COMPANION_COLLISION = false` near top of module.
- Cache `state.laneTracks: { [string]: Rules.PatrolTrack } = {}` inside `build(...)`.
- In `Gym.prepare(...)`:
  - Keep `syncUnlockedEquipment(...)` and `fixed` station pinning (`agent.x = state.zones[zoneId].x`, `agent.z = state.zones[zoneId].z`).
  - Only call `Collision.resolveSmooth(bodies, activeZones, dt)` and write back `bodies` positions when `ENABLE_COMPANION_COLLISION` is `true`.
- In `steerAndStep(...)`:
  - Only call `Collision.steerTarget(...)` when `ENABLE_COMPANION_COLLISION` is `true`.
  - Always step through `Pen.stepWanderAgent(agent, bounds, dt, rng, cfg)` so wall bounds clamping and smooth turning/walking remain active.
- In `Gym.move(...)`:
  - During approach (`now < start`): set `agent.speed = math.clamp(distance / math.max(0.1, start - now - 0.5), 4, 16)` so even a far station across the 130-stud pen is reachable smoothly within the `6s` approach window.
  - During rest patrol (`state and state.track`):
    - Resolve companion key `local key = tostring(part:GetAttribute("CompanionUid") or part.Name)`.
    - Look up or build `state.laneTracks[key] = Rules.computeLaneTrack(state.track, Rules.laneOffsetForKey(key))`.
    - Call `Rules.nextClockwiseTarget(laneTrack, agent.x, agent.z, Rules.PATROL_LOOKAHEAD)`.

### Edge Cases
- `computeInitialDelays(0, rng)`, negative, `NaN`, or `rng()` returning `NaN`/`<0`/`>=1`: returns `{}` or clamped finite values strictly in `[1, 15]`.
- Single companion (`count = 1`): delay is still in `[1, 15]`, never divides by zero.
- Newly hatched companion (`HatchedAt = now`): `math.max(now + delay, hatchedAt + 5)` guarantees at least 5s after hatch before first workout.
- `laneOffsetForKey(nil)` / `laneOffsetForKey("")`: returns `0` cleanly.
- `ENABLE_COMPANION_COLLISION = false`: `PenCollisionRules` remains untouched and all its unit tests continue passing.

## 4. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/PenWorkoutRules.spec.luau` verifies `Rules.approach == 6`, `computeInitialDelays` stratified spread & bounds `[1, 15]` (including `0`, `1`, `10`, bad RNG), `laneOffsetForKey` determinism & bounds `[-1.8, 1.8]`, and `computeLaneTrack` valid clockwise tracks.
- [x] `tests/unit/PenCollisionRules.spec.luau` continues passing unchanged.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content checks + all `lune` tests). 866/866 PASS.

## 5. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-164.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter PenWorkout -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-164.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
