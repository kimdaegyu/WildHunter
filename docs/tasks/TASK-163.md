# TASK-163: 1F Pen Workout Area Overhaul (Tight Cages, 19-Station Unlock Order, Clockwise Rest Patrol, Timed Workouts)

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE (865/865 tests, 95 files)
- **Pillar**: Idle

## 1. Goal
Overhaul the 1F Pen (`50×130` studs) layout and companion workout behavior so that:
1. All 8 Capture Cage pads (`EggSlot_1..8`) sit tightly packed along the lower-left wall (`-X`, `-Z` side), freeing the lower-right wall for bottom dumbbells.
2. Up to 19 numbered workout stations (6 top dumbbells `1,3,5,7,9,11`, 4 bottom dumbbells `13,15,17,19`, and 9 center squat spots `2,4,6,8,10,12,14,16,18`) unlock strictly in numerical order `1..min(maxPenSlots, 19)` as the Pen upgrades, dynamically spawning floor dumbbells as new stations unlock and orienting dumbbell users to face the opposite wall.
3. Workouts run for a random **90–120 seconds** (duration-based instead of rep-count-based), followed by a random **30–60 seconds** rest during which resting companions continuously walk **clockwise** around the central yellow patrol loop.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/LobbyLayoutRules.luau` — Tightly pack `eggLocalOffsets` (8 cages along `-X` wall near `-Z` entrance).
- `src/ReplicatedStorage/Shared/Rules/PenWorkoutRules.luau` — Pure 19-station layout/unlock table, duration-based workout selection (`90–120s` work / `30–60s` rest), duration-based `phase`, and clockwise yellow-loop patrol math.
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau` — Generate `PenWorkout_Station1..19` attachments from `PenWorkoutRules.buildStations(side, depth)` (cleaning legacy `PenWorkout_Dumbbell*`/`PenWorkout_Squat*`), and stamp `PenSlots` attribute on plots when `setPlotPenTier` runs.
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau` — Pass `levelCfg.penSlots` to `LobbyWhiteboxAdapter.setPlotPenTier` (optional arg) so `PenSlots` stays synced on upgrade/load.
- `src/ServerScriptService/Server/Adapters/PenWorkoutAdapter.luau` — Read unlocked station count from `plot:GetAttribute("PenSlots")` (fallback via `PenLevel` + `FacilityUpgradeDataSheet`), allow concurrent workouts across all free unlocked stations `1..unlockedCount`, and lease `GymDuration` (`90–120s`) + `GymEnd` + `GymReady` (`+30–60s`).
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/PenWorkoutDriver.luau` — Build all 19 station zones from `PenWorkout_Station1..19`, dynamically sync floor dumbbell props when `PenSlots` increases, face `zone.yaw` during workouts, drive `Rules.phase` by duration, and steer resting companions continuously clockwise along the yellow patrol track.
- `tests/unit/LobbyLayoutRules.spec.luau` — Update tight-packed 8-cage offset assertions (`44×44`, `50×100`, `50×130`).
- `tests/unit/PenWorkoutRules.spec.luau` — Add full unit coverage for 19-station geometry/unlock order, opposite-facing dumbbell yaw, duration/rest ranges (`90–120s` / `30–60s`), `pickStation` occupancy rules, duration `phase`, and clockwise patrol geometry.

### Out of Scope (Do NOT touch)
- `src/ReplicatedStorage/Shared/Table/*.xlsx` or `*.txt` (do NOT change `FacilityUpgradeDataSheet` slot counts or `ConstDataSheet`).
- `src/localization/WildHunter.csv`, `LocalizationKeys.luau`, or any UI/HUD views.
- `src/ServerScriptService/Server/Core/DataConfig.luau`, `PlayerStore.luau`, or any DataStore/save schema.
- `src/ReplicatedStorage/Shared/Rules/PenCollisionRules.luau` or `PenWorldRules.luau` (reuse existing collision/wander contracts without breaking existing tests).
- `default.project.json`, Roblox Studio Cloud prefabs, or `docs/HANDOFF.md`.

## 3. Coordinate System Reference (Top-Down Pen View)
Verified against `LobbyLayoutRules.luau` and `LobbyWhiteboxAdapter.luau` (`side = 50`, `depth = 130`):
- **Local `-Z`** (`-65`): Gate / entrance (left side in top-down screenshot).
- **Local `+Z`** (`+65`): Back wall (right side in top-down screenshot).
- **Local `+X`** (`+25`): Top wall in top-down screenshot (viewer-left from plaza).
- **Local `-X`** (`-25`): Bottom wall in top-down screenshot (viewer-right from plaza; holds cages + bottom dumbbells).
- **Yaw convention** (`CFrame.Angles(0, yaw, 0)` has `LookVector = (-sin(yaw), 0, -cos(yaw))`):
  - `yaw = math.pi / 2` → looks toward `-X` (top-wall monster faces bottom wall).
  - `yaw = -math.pi / 2` → looks toward `+X` (bottom-wall monster faces top wall).
  - `yaw = 0` → looks toward `-Z` (center squat monster faces gate).
- **Clockwise in top-down (`+Z` right, `+X` up)**:
  - Top lane (`+X`): `-Z → +Z`
  - Right arc (`+Z`): `+X → -X`
  - Bottom lane (`-X`): `+Z → -Z`
  - Left arc (`-Z`): `-X → +X`

## 4. Specification & Data Contracts

### 4.1 `LobbyLayoutRules.luau` — Tight 8-Cage Layout (Red Boxes)
Replace the wide spread inside `eggLocalOffsets(width, depth, count)` with tight packing from the entrance side (`-Z`) along the bottom wall (`-X`):
- `x = -(width / 2 - 4.5)` (`-20.5` for `width = 50`, `-17.5` for `width = 44`).
- If `slots == 1`: `{ { x = x, z = 0 } }`.
- For `slots >= 2`:
  - `local marginZ = 6`
  - `local startZ = -(depth / 2) + marginZ`
  - `local maxSpan = math.max(0, depth - marginZ * 2)`
  - `local desiredPitch = 5.2` (4-stud pad + 1.2-stud tight clearance)
  - `local step = math.min(desiredPitch, maxSpan / (slots - 1))`
  - `z_i = startZ + step * (i - 1)` for `i = 1..slots`.
- **Check (`50×130`, `slots = 8`)**: `x = -20.5`, `z = -59.0, -53.8, -48.6, -43.4, -38.2, -33.0, -27.8, -22.6` (last pad right edge at `-20.6`, leaving `-20.6..+64` free for bottom dumbbells `13,15,17,19`).
- **Check (`44×44`, `slots = 8`)**: `x = -17.5`, `startZ = -16`, `step = 32 / 7`, `z[8] = +16` (all strictly inside `penInnerHalfDepth = 19`).

### 4.2 `PenWorkoutRules.luau` — Pure Types, Constants & Functions
Keep 100% pure Luau (`--!strict`, zero Roblox engine globals). Keep `Rules.approach = 16` and existing `Rules.squatPose(...)` unchanged.

```luau
export type StationKind = "Dumbbell" | "Squat"

export type WorkoutStation = {
	id: number,        -- 1..19 (unlock order)
	kind: StationKind,
	row: "Top" | "Center" | "Bottom",
	x: number,
	z: number,
	yaw: number,
	radius: number,
}

export type WorkoutPlan = {
	point: number,                  -- station id 1..19
	kind: StationKind,
	situation: "PenDumbbell" | "PenSquat",
	durationSec: number,            -- integer in [90, 120]
	restSec: number,                -- integer in [30, 60]
}

export type PatrolTrack = {
	laneHalfX: number,
	trackHalfZ: number,
	straightZ: number,
	perimeter: number,
}
```

#### Constants
- `Rules.MAX_STATIONS = 19`
- `Rules.WORKOUT_MIN_SEC = 90`
- `Rules.WORKOUT_MAX_SEC = 120`
- `Rules.REST_MIN_SEC = 30`
- `Rules.REST_MAX_SEC = 60`
- `Rules.STATION_RADIUS = 2.6` (keeps `2.6 + 0.75 * 6.4 = 7.4 < 7.75` so resting bosses on the `±7.75` patrol lanes never collide with top/bottom dumbbells at `±15.5` or center squats at `0`)
- `Rules.PATROL_LOOKAHEAD = 9.0`

#### Exact 19-Station Unlock Table (`Rules.buildStations(side: number, depth: number): { WorkoutStation }`)
Fallback to `side = 50`, `depth = 130` if non-finite or `<= 0`.
- Top dumbbells (`row = "Top"`, `kind = "Dumbbell"`, `x = side * 0.31`, `yaw = math.pi / 2`):
  - `id = 1`: `z = depth * -0.38`
  - `id = 3`: `z = depth * -0.24`
  - `id = 5`: `z = depth * -0.10`
  - `id = 7`: `z = depth * 0.04`
  - `id = 9`: `z = depth * 0.18`
  - `id = 11`: `z = depth * 0.32`
- Bottom dumbbells (`row = "Bottom"`, `kind = "Dumbbell"`, `x = -side * 0.31`, `yaw = -math.pi / 2`):
  - `id = 13`: `z = depth * -0.04`
  - `id = 15`: `z = depth * 0.10`
  - `id = 17`: `z = depth * 0.24`
  - `id = 19`: `z = depth * 0.38`
- Center squats (`row = "Center"`, `kind = "Squat"`, `x = 0`, `yaw = 0`, 9 spots — ignore 10th rightmost circle):
  - `id = 2, 4, 6, 8, 10, 12, 14, 16, 18` (`k = 1..9`): `z = depth * (-0.38 + (k - 1) * 0.09)` (`-0.38, -0.29, -0.20, -0.11, -0.02, 0.07, 0.16, 0.25, 0.34`).
- Return array indexed `1..19` where `stations[id].id == id`.

#### Unlock & Scheduling Functions
1. `Rules.unlockedStationCount(maxPenSlots: number?): number`
   - If non-number, non-finite, or `<= 0` → `0`. Otherwise `math.clamp(math.floor(maxPenSlots), 0, Rules.MAX_STATIONS)`.
2. `Rules.stationKind(stationId: number?): StationKind?`
   - Valid integer `1..19`: odd → `"Dumbbell"`, even → `"Squat"`. Otherwise `nil`.
3. `Rules.rollDurationSec(roll: number): number`
   - Sanitize `roll` (non-finite → `0`, clamp `[0, 1)`), return integer in `[90, 120]`: `90 + math.clamp(math.floor(safeRoll * 31), 0, 30)`.
4. `Rules.rollRestSec(roll: number): number`
   - Sanitize `roll`, return integer in `[30, 60]`: `30 + math.clamp(math.floor(safeRoll * 31), 0, 30)`.
5. `Rules.pickStation(maxPenSlots: number, occupied: { [number]: boolean }?, rollStation: number, rollDuration: number, rollRest: number): WorkoutPlan?`
   - Compute `unlocked = Rules.unlockedStationCount(maxPenSlots)`. If `unlocked <= 0`, return `nil`.
   - Build ordered list `free` of station IDs `id = 1..unlocked` where `not (occupied and occupied[id])`.
   - If `#free == 0`, return `nil`.
   - Pick `chosen = free[1 + math.clamp(math.floor(safeRoll * #free), 0, #free - 1)]`.
   - Determine `kind = Rules.stationKind(chosen) :: StationKind` and `situation = if kind == "Dumbbell" then "PenDumbbell" else "PenSquat"`.
   - Return `{ point = chosen, kind = kind, situation = situation, durationSec = Rules.rollDurationSec(rollDuration), restSec = Rules.rollRestSec(rollRest) }`.
6. `Rules.phase(now: number, start: number, period: number, durationSec: number): (string, number, number)`
   - If any arg is non-finite or `period <= 0` or `durationSec <= 0` or `now >= start + durationSec` → `"Done", 0, 0`.
   - If `now < start` → `"Approach", 0, 0`.
   - Otherwise `local cycles = (now - start) / period` → `"Exercise", math.floor(cycles) + 1, cycles % 1`.

#### Clockwise Yellow-Area Patrol Track Functions
1. `Rules.buildPatrolTrack(side: number, depth: number): PatrolTrack`
   - Sanitize `side` (default `50`, min `10`), `depth` (default `130`, min `20`).
   - `laneHalfX = side * 0.155` (`7.75` for `side = 50`).
   - `trackHalfZ = depth * 0.43` (`55.9` for `depth = 130`).
   - `straightZ = math.max(0, trackHalfZ - laneHalfX)` (`48.15`).
   - `perimeter = 4 * straightZ + 2 * math.pi * laneHalfX`.
2. `Rules.samplePatrolTrack(track: PatrolTrack, s: number): (number, number)`
   - Wrap `u = (if isFinite(s) then s else 0) % track.perimeter`.
   - Segment 1 (`u < 2 * straightZ`, Top lane `+X`, moving `-Z → +Z`): `x = laneHalfX`, `z = -straightZ + u`.
   - Segment 2 (`u < 2 * straightZ + pi * laneHalfX`, Right arc `+Z`, moving `+X → -X`): `angle = (u - 2 * straightZ) / laneHalfX`, `x = laneHalfX * math.cos(angle)`, `z = straightZ + laneHalfX * math.sin(angle)`.
   - Segment 3 (`u < 4 * straightZ + pi * laneHalfX`, Bottom lane `-X`, moving `+Z → -Z`): `x = -laneHalfX`, `z = straightZ - (u - 2 * straightZ - math.pi * laneHalfX)`.
   - Segment 4 (Left arc `-Z`, moving `-X → +X`): `angle = (u - 4 * straightZ - math.pi * laneHalfX) / laneHalfX`, `x = -laneHalfX * math.cos(angle)`, `z = -straightZ - laneHalfX * math.sin(angle)`.
3. `Rules.nearestTrackDistance(track: PatrolTrack, x: number, z: number): number`
   - Project `(x, z)` onto all 4 stadium segments (top straight, right semicircle, bottom straight, left semicircle) and return the arc-length `s ∈ [0, perimeter)` with smallest squared Euclidean distance (on exact tie at `(0, 0)`, prefer Segment 1 top straight).
4. `Rules.nextClockwiseTarget(track: PatrolTrack, x: number, z: number, lookAhead: number?): (number, number)`
   - `local s = Rules.nearestTrackDistance(track, x, z)`
   - `local step = if isFinite(lookAhead) and (lookAhead :: number) > 0 then lookAhead :: number else Rules.PATROL_LOOKAHEAD`
   - Return `Rules.samplePatrolTrack(track, s + step)`.

### 4.3 Adapters & Client Wiring
1. **`LobbyWhiteboxAdapter.luau`**:
   - Require `PenWorkoutRules`.
   - In `placePlot(...)`: remove any existing `PenWorkout_Dumbbell*`, `PenWorkout_Squat*`, or `PenWorkout_Station*` attachments on `ground`, then create `PenWorkout_Station1..19` from `PenWorkoutRules.buildStations(side, depth)` at `(station.x, top, station.z)` with attributes `StationId = station.id`, `StationKind = station.kind`, `StationYaw = station.yaw`.
   - Extend `LobbyWhiteboxAdapter.setPlotPenTier(slotIndex: number, penLevel: number, explicitPrefabName: string?, penSlots: number?)`:
     - Resolve `slots`: use `penSlots` if finite `>= 0`; otherwise look up `FacilityUpgradeDataSheet` (`FacilityType == "Pen"`, `Level == penLevel`) and read `PenSlots` (fallback `4`).
     - Always `plot:SetAttribute("PenSlots", math.floor(slots))` (both on early-return same-tier branch and full swap branch).
2. **`IdleLoopAdapter.luau`**:
   - In the pen sync path (`LobbyWhiteboxAdapter.setPlotPenTier(...)`), pass `if levelCfg ~= nil then levelCfg.penSlots else nil` as the 4th argument.
3. **`PenWorkoutAdapter.luau`**:
   - Resolve `maxSlots` from `plot:GetAttribute("PenSlots")` (if missing/non-number, fall back to `FacilityUpgradeDataSheet` lookup by `plot:GetAttribute("PenLevel")`, default `4`).
   - `local unlocked = Rules.unlockedStationCount(maxSlots)`.
   - Track `occupied: { [number]: boolean } = {}`.
   - For each valid Boss companion token in `IdleDynamic`:
     - Read `point = part:GetAttribute("GymPoint")`.
     - If `point` is set and (`now >= (part:GetAttribute("GymEnd") or 0)` or `point < 1` or `point > unlocked` or `occupied[point]`): clear `GymPoint = nil`, `point = nil`.
     - If `point`: `occupied[point] = true`.
     - Else if `now >= (part:GetAttribute("GymReady") or ((part:GetAttribute("HatchedAt") or 0) + 5))`: insert into `ready`.
   - Loop while `#ready > 0`:
     - Pop random token from `ready`.
     - Call `local plan = Rules.pickStation(unlocked, occupied, rng:NextNumber(), rng:NextNumber(), rng:NextNumber())`; if `nil`, `break`.
     - Select animation row from `BossCutsceneDataSheet` / `BossAnimationDataSheet` for `plan.situation`. Validate finite `period > 0`.
     - Set attributes:
       - `start = now + Rules.approach`
       - `finish = start + plan.durationSec`
       - `GymStart = start`, `GymPeriod = period`, `GymDuration = plan.durationSec`, `GymReps = nil`, `GymClip = row.AnimClip`, `GymSfx = row.SfxCue`, `GymEnd = finish`, `GymReady = finish + plan.restSec`, `GymPoint = plan.point`.
     - Mark `occupied[plan.point] = true`.
4. **`PenWorkoutDriver.luau`**:
   - Read `PenWorkout_Station1..19` attachments into `state.zones[1..19]` (`{ id, kind, x, z, yaw, radius = Rules.STATION_RADIUS }`). Build `state.track = Rules.buildPatrolTrack(side, depth)` from `plot.model:GetAttribute("PlotSideLength")`/`PlotDepth` (fallback `50`, `130`).
   - Add `syncUnlockedEquipment(state, plot, pivot, unlockedCount)`:
     - Read `unlockedCount = Rules.unlockedStationCount(plot.model:GetAttribute("PenSlots") or 4)`.
     - Whenever `state.unlockedCount ~= unlockedCount`, update `state.unlockedCount = unlockedCount`:
       - For every `id = 1..Rules.MAX_STATIONS`:
         - If `zones[id].kind == "Dumbbell"` and `id <= unlockedCount`: ensure `state.ground[id]` pair of 2 `PenDumbbell` clones exists at `pivot * CFrame.new(zone.x, 0.76, zone.z + sideOffset * 2.4) * CFrame.Angles(0, zone.yaw, 0)` (`sideOffset ∈ { -1, 1 }`).
         - Otherwise destroy any existing `state.ground[id]` clones and clear `state.ground[id] = nil`.
     - Ensure any companion currently holding dumbbells for `id` keeps `state.ground[id]` hidden (`LocalTransparencyModifier = 1`) and releases cleanly when done.
   - In `Gym.prepare(...)`:
     - Call `syncUnlockedEquipment(...)`.
     - Build sparse `activeZones: { [number]: Collision.Zone }`:
       - Include every unlocked dumbbell station (`id <= unlockedCount` and `kind == "Dumbbell"`).
       - Include any squat station currently occupied by a `fixed` companion.
       - Pass `activeZones` (NOT all 19) to `Collision.resolveSmooth(bodies, activeZones, dt)` and store `state.activeZones = activeZones`.
     - Remove the old loop that forced walking companions to `Idle` when near a zone (patrol track already clears all stations, and `Collision.steerTarget` handles detours).
   - In `Gym.move(...)`:
     - When `zone` is active (`now >= start` and `now < gymEnd`): pin `(agent.x, agent.z) = (zone.x, zone.z)`, set `agent.yaw = zone.yaw`, `agent.bobY = 0`, `agent.state = "Idle"`, `agent.waitRemaining = 0`, return `agent, own`.
     - When approaching (`now < start`): walk toward `(zone.x, zone.z)` (same speed clamp as before) using `state.activeZones` for `Collision.steerTarget`.
     - **When resting (no active/approaching workout)**:
       - Compute `local tx, tz = Rules.nextClockwiseTarget(state.track, agent.x, agent.z, Rules.PATROL_LOOKAHEAD)`.
       - Set `agent.targetX = tx`, `agent.targetZ = tz`, `agent.state = "Walk"`, `agent.waitRemaining = 0`.
       - If `not (agent.speed > 0)` then roll `agent.speed = cfg.walkSpeedMin + (cfg.walkSpeedMax - cfg.walkSpeedMin) * rng()`.
       - Steer with `Collision.steerTarget(..., state.activeZones, tx, tz)`, step via `Pen.stepWanderAgent(agent, bounds, dt, rng, cfg)`, and keep `nextAgent.state = "Walk"` / `nextAgent.waitRemaining = 0` so resting monsters continuously stroll clockwise without pausing.
   - In `Gym.animate(...)`:
     - Read `duration = part:GetAttribute("GymDuration")`; if nil/invalid, fall back to `(part:GetAttribute("GymEnd") or 0) - start`.
     - Call `local phase, rep, u = Rules.phase(now, start, period, duration)`.
     - Check `state.zones[zone].kind == "Dumbbell"` (instead of `zone <= 4`) to bind dumbbells & hide `state.ground[zone]`.

### Edge Cases
- `PenSlots == 0`, negative, `NaN`, or `> 19`: `unlockedStationCount` clamps strictly to `[0, 19]`; `pickStation` returns `nil` when `0`.
- Plot upgraded mid-session (`PenSlots` increases e.g. `4 → 5`, `12 → 13`): floor dumbbells for newly unlocked odd stations appear immediately on the client without re-logging or rebuilding the plot.
- Plot vacated (`OwnerUserId = 0`, reset to `PenLevel = 1` / `PenSlots = 4`): extra dumbbells above station 4 are destroyed cleanly without leaking instances.
- All unlocked stations currently occupied: `pickStation` returns `nil`, extra companions keep patrolling clockwise without stealing an occupied station.
- `period <= 0`, `durationSec <= 0`, or `NaN`: `Rules.phase` returns `"Done", 0, 0`.
- Resting companion finishing at top dumbbell (`+15.5`), bottom dumbbell (`-15.5`), or exact center `(0, 0)`: `nextClockwiseTarget` smoothly guides it back onto the yellow track and proceeds clockwise with zero NaN.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/LobbyLayoutRules.spec.luau` verifies tight 8-cage layout along `-X` wall (`50×130` occupies `-59.0..-22.6`, leaving `-20.6..+64` free for bottom dumbbells; `44×44` stays inside bounds).
- [x] `tests/unit/PenWorkoutRules.spec.luau` verifies:
  - 19 stations (`1..19`), exact odd=Dumbbell (top 6 `1..11` facing `-X` / `yaw = +pi/2`, bottom 4 `13..19` facing `+X` / `yaw = -pi/2`) and even=Squat (center 9 `2..18`, no 10th spot).
  - `unlockedStationCount` clamps `[0, 19]` and `pickStation` unlocks strictly in `1..19` order without selecting occupied or locked stations.
  - `durationSec ∈ [90, 120]`, `restSec ∈ [30, 60]`, and `phase` transitions `Approach → Exercise (looping reps) → Done` strictly by `durationSec`.
  - `nextClockwiseTarget` / `samplePatrolTrack` advance strictly clockwise in top-down `(Z right, X up)` across all 4 segments, with positive clearance from all 19 stations.
  - Pure Luau static check (zero Roblox engine globals in `PenWorkoutRules.luau`).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content checks + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-163.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter PenWorkout -SkipContentCheck` and `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter LobbyLayout -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-163.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
