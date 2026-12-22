# TASK-165: Yellow-Track Spawn, Clockwise Highway-to-Station Routing, and Slim Companion Collision

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE (868/868 tests, 95 files)
- **Pillar**: Idle

## 1. Goal
Restore natural companion-to-companion collision in the 1F Pen without deadlocks by:
1. Spawning loaded companions evenly along the yellow clockwise patrol track instead of clumping them in the center grid.
2. Routing approaching companions along the clockwise yellow track first ("highway") and turning perpendicularly into their assigned station only once beside it ("off-ramp"), eliminating diagonal cross-pen traffic and head-on collisions.
3. Re-enabling companion collision with slim core radii (`Boss 3.0`, `Mob 1.8`, `Station 1.5`) so companions never ghost through each other while keeping ample lateral passing room inside the `15.5`-stud aisle.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/PenWorkoutRules.luau` — Update `approach = 10`, `STATION_RADIUS = 1.5`, `PATROL_LANE_OFFSET_MAX = 1.2`, add `BOSS_COLLISION_RADIUS = 3.0`, `MOB_COLLISION_RADIUS = 1.8`, `ENTRY_SWITCH_DIST = 10.0`, and add pure functions `spawnPointOnTrack`, `stationEntryDistance`, and `approachStep`.
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau` — Update `companionSpreadCFrame(plot, index, totalCount)` to spawn loaded companions evenly along `PenWorkoutRules.buildPatrolTrack(side, depth)` using `PenWorkoutRules.spawnPointOnTrack`.
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/PenWorkoutDriver.luau` — Set `ENABLE_COMPANION_COLLISION = true`, use slim collision radii (`min(bodyRadius * 0.45, BOSS/MOB_COLLISION_RADIUS)`), and drive approach movement via `Rules.approachStep` with smooth arrival pacing (`speed = clamp(remainingPathDist / max(0.2, start - now - 0.35), 4, 18)`).
- `tests/unit/PenWorkoutRules.spec.luau` — Update updated constant assertions and add unit tests covering `spawnPointOnTrack`, `stationEntryDistance`, and `approachStep` (Top/Bottom/Center clockwise highway cruise + off-ramp switch + edge cases).

### Out of Scope (Do NOT touch)
- `src/ReplicatedStorage/Shared/Rules/PenCollisionRules.luau` and `tests/unit/PenCollisionRules.spec.luau`.
- `src/ReplicatedStorage/Shared/Rules/LobbyLayoutRules.luau`, `PenWorldRules.luau`, `PenWorkoutAdapter.luau`, `LobbyWhiteboxAdapter.luau`.
- Any Excel/CSV/DataStore/UI files or `docs/HANDOFF.md`.

## 3. Specification & Data Contracts

### 3.1 `PenWorkoutRules.luau` (100% Pure Luau)
Constants:
```luau
Rules.approach = 10
Rules.STATION_RADIUS = 1.5
Rules.BOSS_COLLISION_RADIUS = 3.0
Rules.MOB_COLLISION_RADIUS = 1.8
Rules.PATROL_LANE_OFFSET_MAX = 1.2
Rules.ENTRY_SWITCH_DIST = 10.0
```
*(Geometry check: slim boss radius `3.0` → pair minDist `0.75 * 6.0 = 4.5` studs; boss-to-station minDist `1.5 + 0.75 * 3.0 = 3.75` studs; lane X `7.75 ± 1.2 ∈ [6.55, 8.95]` gives `≥ 2.8` studs clearance on both sides from stations at `0` and `±15.5`, eliminating 3-way deadlocks.)*

New pure functions:
1. **`Rules.spawnPointOnTrack(track: PatrolTrack, index: number, totalCount: number): (number, number, number)`**
   - Sanitize `n = math.max(1, math.floor(if isFinite(totalCount) and totalCount >= 1 then totalCount else 1))`.
   - Sanitize `idx = math.clamp(math.floor(if isFinite(index) then index else 1), 1, n)`.
   - `local s = ((idx - 1) / n) * track.perimeter`
   - `local x, z = Rules.samplePatrolTrack(track, s)`
   - `local nx, nz = Rules.samplePatrolTrack(track, s + 2.0)`
   - `local dx, dz = nx - x, nz - z`
   - `local yaw = if dx * dx + dz * dz > 1e-8 then math.atan2(-dx, -dz) else 0`
   - Return `x, z, yaw`.
2. **`Rules.stationEntryDistance(track: PatrolTrack, station: WorkoutStation, currentX: number?, currentZ: number?): number`**
   - Computes the arc-length `s ∈ [0, track.perimeter)` on `track` directly adjacent to `station`:
     - `local straightZ = track.straightZ`
     - `local clampedZ = math.clamp(if isFinite(station.z) then station.z else 0, -straightZ, straightZ)`
     - `local topS = clampedZ + straightZ` (on Segment 1 top straight `x = +laneHalfX`)
     - `local bottomS = 2 * straightZ + math.pi * track.laneHalfX + (straightZ - clampedZ)` (on Segment 3 bottom straight `x = -laneHalfX`)
     - If `station.row == "Top"` → return `wrapDistance(track, topS)`.
     - If `station.row == "Bottom"` → return `wrapDistance(track, bottomS)`.
     - For `station.row == "Center"` (Squat):
       - If `isFinite(currentX) and isFinite(currentZ)`:
         - `local curS = Rules.nearestTrackDistance(track, currentX :: number, currentZ :: number)`
         - `local fwdTop = wrapDistance(track, topS - curS)`
         - `local fwdBottom = wrapDistance(track, bottomS - curS)`
         - Return whichever of `topS` or `bottomS` has the smaller forward clockwise distance (`if fwdTop <= fwdBottom then wrapDistance(track, topS) else wrapDistance(track, bottomS)`).
       - Otherwise return `wrapDistance(track, topS)`.
3. **`Rules.approachStep(track: PatrolTrack, station: WorkoutStation, x: number, z: number, lookAhead: number?): (number, number, number, boolean)`**
   - Returns `(targetX, targetZ, remainingPathDist, directEntry)`:
   - Sanitize `px = if isFinite(x) then x else 0`, `pz = if isFinite(z) then z else 0`.
   - `local directDist = math.sqrt((station.x - px) ^ 2 + (station.z - pz) ^ 2)`
   - `local curS = Rules.nearestTrackDistance(track, px, pz)`
   - `local entryS = Rules.stationEntryDistance(track, station, px, pz)`
   - `local arcRemaining = wrapDistance(track, entryS - curS)`
   - `local ex, ez = Rules.samplePatrolTrack(track, entryS)`
   - `local offRampDist = math.sqrt((station.x - ex) ^ 2 + (station.z - ez) ^ 2)`
   - If `arcRemaining <= Rules.ENTRY_SWITCH_DIST or directDist <= offRampDist + 2.5`:
     - Return `station.x, station.z, directDist, true` (final perpendicular entry into station).
   - Otherwise (cruise clockwise along yellow track):
     - `local stepLimit = if isFinite(lookAhead) and (lookAhead :: number) > 0 then lookAhead :: number else Rules.PATROL_LOOKAHEAD`
     - `local step = math.min(arcRemaining, stepLimit)`
     - `local tx, tz = Rules.samplePatrolTrack(track, curS + step)`
     - Return `tx, tz, arcRemaining + offRampDist, false`.

### 3.2 `IdleLoopAdapter.luau`
- Require `PenWorkoutRules` from `ReplicatedStorage.Shared.Rules.PenWorkoutRules`.
- Update `companionSpreadCFrame(plot: Model, index: number, totalCount: number?): CFrame`:
  - Read `PlotSideLength` (default `50`) and `PlotDepth` (default `130`) attributes from `plot` (finite `> 0` check).
  - `local track = PenWorkoutRules.buildPatrolTrack(side, depth)`
  - `local x, z, yaw = PenWorkoutRules.spawnPointOnTrack(track, index, totalCount or 1)`
  - Return `plot:GetPivot() * CFrame.new(x, COMPANION_BASE_HEIGHT, z) * CFrame.Angles(0, yaw, 0)`.
- Update call sites in `IdleLoopAdapter.luau` to pass `#session.profile.penMonsters` as `totalCount` (while keeping `isNewHatch` spawning at `EggSlot_<n>` unchanged).

### 3.3 `PenWorkoutDriver.luau`
- Set `local ENABLE_COMPANION_COLLISION = true`.
- Add helper `slimCollisionRadius(bodyRadius: number, isBoss: boolean): number`:
  - `local cap = if isBoss then Rules.BOSS_COLLISION_RADIUS else Rules.MOB_COLLISION_RADIUS`
  - `return math.min(math.max(0.5, bodyRadius * 0.45), cap)`
- Use `slimCollisionRadius(c.bodyRadius, c.isBoss)` in `Gym.prepare` (for `bodies[i].radius`) and in `steerAndStep` fallback `tempBody.radius`.
- Update `Gym.move` during approach (`zone and start and now < gymEnd and now < start`):
  - Compute `local tx, tz, remainingDist, directEntry = Rules.approachStep(state.track, zone, agent.x, agent.z, Rules.PATROL_LOOKAHEAD)`.
  - Set `agent.targetX = tx`, `agent.targetZ = tz`.
  - If `directEntry and remainingDist < 1.0`:
    - `agent.state = "Idle"`, `agent.waitRemaining = 0.5`.
  - Else:
    - `agent.state = "Walk"`, `agent.waitRemaining = 0`.
    - `agent.speed = math.clamp(remainingDist / math.max(0.2, start - now - 0.35), 4, 18)`.
  - Call `steerAndStep(state, part, agent, bounds, dt, rng, cfg, radius, if directEntry then zoneId else nil)`.
  - Preserve `zone` attribute on `bodies[i]` in `Gym.prepare` as `zoneId` when `fixed` or when close to `zoneId`, so companions never get blocked out of their own station during final entry.

### Edge Cases
- `spawnPointOnTrack` with `totalCount = 0`, `1`, `19`, or `NaN`: always returns finite `(x, z, yaw)` on the track without divide-by-zero.
- `approachStep` when a companion is on the bottom lane (`-X`) heading for a top dumbbell (`+X`): cruises clockwise around the left arc (`-Z`) onto the top lane instead of cutting diagonally across center squats (`x = 0`).
- `approachStep` when a companion is already standing right next to its station (`directDist <= offRampDist + 2.5`): immediately returns `directEntry = true` without looping an extra lap around the entire pen.
- `approachStep` for a Center squat picks whichever lane (top or bottom) has the shorter clockwise arc-length from the companion's current position.

## 4. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/PenWorkoutRules.spec.luau` verifies updated constants (`approach = 10`, `STATION_RADIUS = 1.5`, `BOSS_COLLISION_RADIUS = 3.0`, `MOB_COLLISION_RADIUS = 1.8`, `PATROL_LANE_OFFSET_MAX = 1.2`), `spawnPointOnTrack` full-perimeter spacing + clockwise yaw, and `stationEntryDistance` / `approachStep` clockwise highway routing & direct off-ramp switching for Top/Bottom/Center stations.
- [ ] `tests/unit/PenCollisionRules.spec.luau` continues passing unchanged.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content checks + all `lune` tests).

## 5. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-165.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter PenWorkout -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-165.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
