# TASK-166: Shift Squat Row Clear of Patrol Curves, Uniform Walk Speed (3.2), and Walk Animation While Sliding

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE (869/869 tests, 95 files)
- **Pillar**: Idle

## 1. Goal
Fix three 1F Pen companion movement issues observed in Studio playtesting:
1. **Front-Squat vs Patrol Curve Deadlock**: Shift the 9 center squat stations inward (`zFrac = -0.28..+0.28`, `z = -36.4..+36.4`) and tighten the patrol track longitudinal extent (`trackHalfZ = depth * 0.41 = 53.3`) so both the front (`-Z`) and back (`+Z`) semicircle patrol curves clear the end squat stations by `~16.9` studs and stay inside large-boss wall bounds (`±55`).
2. **Uniform Slowest Speed (`3.2` studs/s)**: Move every companion (resting patrol and workout approach alike) at the same slowest Pen walk speed (`3.2` studs/s) so companions never overtake/rear-end each other on the clockwise track, and start workouts upon physical arrival (no teleportation, no idle waiting at stations).
3. **No Sliding Without Walk Animation**: Play the walk animation whenever a non-exercising companion's actual XZ position changes (including collision push/slide displacement), not only when `agent.state == "Walk"`.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/PenWorkoutRules.luau` — Shift center squat Z fractions (`-0.28 + (k - 1) * 0.07`, `k = 1..9`), tighten patrol track `trackHalfZ = safeDepth * 0.41`, set `UNIFORM_WALK_SPEED = 3.2`, `SLIDE_WALK_MIN_SPEED = 0.35`, `approach = 18` (travel budget added to workout lease), and add pure `isVisuallyMoving(agentState, movedDist, dt): boolean`.
- `src/ServerScriptService/Server/Adapters/PenWorkoutAdapter.luau` — Set `GymStart = now` (immediate departure) and `GymDuration = Rules.approach + plan.durationSec`, `GymEnd = now + Rules.approach + plan.durationSec`, `GymReady = finish + plan.restSec` so companions walk at uniform `3.2` studs/s and begin exercising immediately on arrival without teleporting.
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/PenWorkoutDriver.luau` — Drive both rest patrol and workout approach at `Rules.UNIFORM_WALK_SPEED` (`3.2`), track per-part physical arrival (`state.arrivedByPart[part] == start`, with late-join snap only if `now - start > 25`), start exercising immediately upon reaching the station (no teleport at `now >= start`), and keep `ENABLE_COMPANION_COLLISION = true`.
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau` — Record each companion's pre-frame XZ (`prevX, prevZ`) before `Gym.prepare` / `Gym.move`, compute actual XZ displacement `movedDist`, and pass `Rules.isVisuallyMoving(nextAgent.state, movedDist, dt)` as `moving` for animation selection so pushed/sliding companions always play their walk clip.
- `tests/unit/PenWorkoutRules.spec.luau` — Update squat Z positions, track `trackHalfZ` (`0.41`), `approach = 18`, and add tests verifying `>= 15` stud clearance between end squats (`#2` and `#18`) and patrol semicircle apexes, `UNIFORM_WALK_SPEED == 3.2`, and `isVisuallyMoving` (Walk state, Idle + collision slide, Idle stationary, NaN/0 dt).

### Out of Scope (Do NOT touch)
- `src/ReplicatedStorage/Shared/Rules/PenCollisionRules.luau`, `PenWorldRules.luau`, `LobbyLayoutRules.luau`.
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`, `IdleLoopAdapter.luau`.
- Any Excel/CSV/DataStore/UI files or `docs/HANDOFF.md`.

## 3. Specification & Data Contracts

### 3.1 `PenWorkoutRules.luau` (100% Pure Luau)
Constants:
```luau
Rules.approach = 18
Rules.UNIFORM_WALK_SPEED = 3.2
Rules.SLIDE_WALK_MIN_SPEED = 0.35
```
Geometry updates:
1. **`Rules.buildStations(side, depth)`** — Center squats (`id = 2, 4, 6, 8, 10, 12, 14, 16, 18`, `k = 1..9`):
   - `local fraction = -0.28 + (k - 1) * 0.07` → `-0.28, -0.21, -0.14, -0.07, 0.00, 0.07, 0.14, 0.21, 0.28` (`-36.4 .. +36.4` for `depth = 130`, spacing `9.1` studs).
   - Top dumbbells (`1,3,5,7,9,11`) and Bottom dumbbells (`13,15,17,19`) remain unchanged.
2. **`Rules.buildPatrolTrack(side, depth)`**:
   - `laneHalfX = safeSide * 0.155` (`7.75` for `side = 50`).
   - `trackHalfZ = safeDepth * 0.41` (`53.3` for `depth = 130`; stays inside large-boss `±55` wall bounds and clears `#2` at `-36.4` and `#18` at `+36.4` by `16.9` studs at both front and rear curves).
   - `straightZ = math.max(0, trackHalfZ - laneHalfX)` (`45.55`).
   - `perimeter = 4 * straightZ + 2 * math.pi * laneHalfX`.
3. **`Rules.isVisuallyMoving(agentState: string?, movedDist: number?, dt: number?): boolean`**
   - If `agentState == "Walk"`, return `true`.
   - If `isFinite(movedDist) and isFinite(dt) and (dt :: number) > 0 and (movedDist :: number) >= 0`:
     - Return `((movedDist :: number) / (dt :: number)) >= Rules.SLIDE_WALK_MIN_SPEED`.
   - Otherwise return `false`.

### 3.2 `PenWorkoutAdapter.luau`
In `Adapter.step(plot, rng)` when leasing a station:
- `local start = now`
- `local totalDuration = Rules.approach + plan.durationSec`
- `local finish = start + totalDuration`
- Set attributes:
  - `GymStart = start`
  - `GymPeriod = period`
  - `GymDuration = totalDuration`
  - `GymReps = nil`
  - `GymClip = row.AnimClip`
  - `GymSfx = row.SfxCue`
  - `GymEnd = finish`
  - `GymReady = finish + plan.restSec`
  - `GymPoint = plan.point`
- Note: `Rules.phase(now, start, period, totalDuration)` enters `"Exercise"` as soon as the client arrives and continues looping until `finish`.

### 3.3 `PenWorkoutDriver.luau`
- Keep `ENABLE_COMPANION_COLLISION = true`.
- Add `state.arrivedByPart: { [BasePart]: number } = {}` inside `build(...)` (stores the `GymStart` timestamp for which `part` has physically arrived at its station; clear stale entries when a part leaves or its `GymStart` changes or `Gym.clear` runs).
- Update `Gym.prepare(...)`:
  - A companion is `fixed` ONLY when `zoneId ~= nil` AND `now < gymEnd` AND `state.arrivedByPart[part] == start` (do NOT force-snap/teleport unarrived companions onto the station just because `now >= start`).
  - Keep `occupiedSquats[zoneId] = true` for `fixed` squat companions and `activeZones` for unlocked dumbbells + occupied squats.
- Update `Gym.move(...)`:
  - Always set `agent.speed = Rules.UNIFORM_WALK_SPEED` (`3.2`) for both workout approach and rest patrol (uniform speed across all Pen companions, both Boss and Mob).
  - When `zone and start and now < gymEnd`:
    - Check arrival:
      - `local alreadyArrived = state.arrivedByPart[part] == start`
      - Late-streamed observer snap: if `not alreadyArrived and (now - start) > 25` and `state.seenPart[part] ~= true` (first frame this client saw an already-ongoing workout), mark `alreadyArrived = true`.
    - If `alreadyArrived`:
      - `state.arrivedByPart[part] = start`
      - Pin `agent.x = zone.x`, `agent.z = zone.z`, `agent.yaw = zone.yaw`, `agent.bobY = 0`, `agent.state = "Idle"`, `agent.waitRemaining = 0`, return `agent, zoneId`.
    - Otherwise (approaching at uniform speed `3.2`):
      - `local tx, tz, remainingDist, directEntry = Rules.approachStep(state.track, zone, agent.x, agent.z, Rules.PATROL_LOOKAHEAD)`
      - If `directEntry and remainingDist <= 1.2`:
        - `state.arrivedByPart[part] = start`
        - Pin `agent.x = zone.x`, `agent.z = zone.z`, `agent.yaw = zone.yaw`, `agent.bobY = 0`, `agent.state = "Idle"`, `agent.waitRemaining = 0`, return `agent, zoneId`.
      - Else:
        - `agent.targetX = tx`, `agent.targetZ = tz`, `agent.state = "Walk"`, `agent.waitRemaining = 0`, `agent.speed = Rules.UNIFORM_WALK_SPEED`.
        - Call `steerAndStep(state, part, agent, bounds, dt, rng, cfg, radius, if directEntry then zoneId else nil)`.
        - Keep `nextAgent.state = "Walk"`, `nextAgent.waitRemaining = 0`, return `nextAgent, nil`.
  - When resting (no active workout):
    - Clear `state.arrivedByPart[part] = nil`.
    - Drive clockwise patrol along `laneTrack` with `agent.speed = Rules.UNIFORM_WALK_SPEED` (`3.2`), keeping `nextAgent.state = "Walk"`, `nextAgent.waitRemaining = 0`.
  - Mark `state.seenPart[part] = true` once processed; clean `arrivedByPart` and `seenPart` entries for parts no longer in `plot.companions` during `Gym.prepare` to avoid leaks.

### 3.4 `PenWorldController.client.luau`
- Require `PenWorkoutRules` from `ReplicatedStorage.Shared.Rules.PenWorkoutRules`.
- In `stepCompanions(plot, dynamic, pivot, dt)`:
  - Before calling `Gym.prepare(...)`, snapshot each companion's current XZ (`prevPosByPart[part] = { x = agent.x, z = agent.z }`) when `companion.agent ~= nil`.
  - After `nextAgent, zone = Gym.move(...)` (and after `Gym.animate(...)` returns `false`), compute:
    - `local prev = prevPosByPart[part]`
    - `local movedDist = if prev ~= nil then math.sqrt((nextAgent.x - prev.x) ^ 2 + (nextAgent.z - prev.z) ^ 2) else 0`
    - `local moving = PenWorkoutRules.isVisuallyMoving(nextAgent.state, movedDist, dt)`
  - Use `moving` when calling `AnimationContractRules.resolvePenCompanionClips(companion.prefabName, companion.isBoss, moving)`.

### Edge Cases
- Front (`#2`) and rear (`#18`) squats vs patrol semicircle apexes: distance `53.3 - 36.4 = 16.9` studs (`>= 15` studs) on both ends; zero intersection with patrol curves.
- Companion pushed sideways by collision while `agent.state == "Idle"` (e.g. `movedDist = 0.05` in `dt = 1/60` → `3.0 >= 0.35`): `isVisuallyMoving` returns `true` so walk animation plays instead of sliding.
- Stationary idle companion (`movedDist = 0` or micro-jitter `1e-5` in `1/60` → `0.0006 < 0.35`): `isVisuallyMoving` returns `false` so idle animation stays steady.
- Companion leaves Pen or plot clears: `arrivedByPart` and `seenPart` entries are pruned with zero memory leak.
- Approaching companion whose `GymEnd` expires before arrival: exits cleanly into clockwise rest patrol without getting stuck.

## 4. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/PenWorkoutRules.spec.luau` verifies:
  - Center squats `#2..18` span `-0.28..+0.28` (`-36.4..+36.4` for `depth = 130`).
  - Patrol track `trackHalfZ = 0.41 * depth` (`53.3`), with `>= 15` studs clearance from both `#2` and `#18` squats at the front and back curves.
  - `UNIFORM_WALK_SPEED == 3.2`, `SLIDE_WALK_MIN_SPEED == 0.35`, `approach == 18`.
  - `isVisuallyMoving` handles `Walk`, `Idle` + sliding (`>= 0.35` studs/s), `Idle` stationary, and non-finite/`<= 0` inputs.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content checks + all `lune` tests).

## 5. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-166.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter PenWorkout -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-166.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
