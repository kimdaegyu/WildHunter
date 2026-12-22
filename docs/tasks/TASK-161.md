# TASK-161 — Pen Smooth Priority Yielding & Grounded Procedural Squat

- **Owner**: Antigravity
- **Status**: DONE (`scripts/verify.ps1` exit 0, 95 files / 862/862 PASS)
- **Pillar**: IdleGrowth

## 1. Goal
Eliminate Pen companion collision jitter by replacing discrete 10 Hz symmetric push-back with smooth per-frame priority yielding (larger size wins; equal size -> earlier-created wins) and fix procedural squat foot sinking by caching rest-pose leg kinematics once instead of reading transformed bone positions each frame.

## 2. Scope & Files
- `src/ReplicatedStorage/Shared/Rules/PenCollisionRules.luau`
- `src/ReplicatedStorage/Shared/Rules/PenWorkoutRules.luau`
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/PenWorkoutDriver.luau`
- `tests/unit/PenCollisionRules.spec.luau`
- `tests/unit/PenWorkoutRules.spec.luau`

### Out of Scope
- DataStore / save schema changes, Excel data sheets, localization keys, Studio cloud publish, git commit/push.

## 3. Specification & Data Contracts
- **`PenCollisionRules`**:
  - Extend `Body` with optional `size: number?`, `order: number?`, `dirX: number?`, `dirZ: number?`, `moving: boolean?`.
  - Priority: `fixed` > larger `size` (fallback `radius`, eps `1e-4`) > lower `order` (earlier created) > tie (equal split).
  - Preserve `resolve(bodies, zones)` deterministic full resolution.
  - Add `resolveSmooth(bodies, zones, dt)` for smooth per-frame separation with tangential slide-aside when a higher-priority moving body approaches a lower-priority body (no teleport pop / jitter).
  - Add `steerTarget(selfIndex, bodies, zones, targetX, targetZ): (number, number)` so walking agents steer around blocked workout zones and `fixed` / strictly higher-priority bodies without deflecting dominant agents.
- **`PenWorkoutRules`**:
  - Add pure `squatPose(u, aL, bL, aR?, bR?): SquatPose` computing exact rest-pose-anchored hip shift (`hipY <= 0`, taking `max(shiftL.y, shiftR.y)` so neither foot drops below floor Y) and joint angles.
- **Adapters / Client**:
  - `IdleLoopAdapter`: stamp ascending `SpawnOrder` attribute on companion tokens (preserved across syncs).
  - `PenWorldController` & `PenWorkoutDriver`: solve collision smoothly every frame with deterministic body order, pass `size`/`order`/direction, use `steerTarget` for walking agents; for procedural squat, stop all playing Animator tracks with `fadeTime = 0`, reset all `Bone.Transform = CFrame.identity`, cache rest axes & leg vectors once, and drive from `PenWorkoutRules.squatPose`.

## 4. Acceptance Criteria
- Unit tests verify size priority, creation-order tie-breaking, smooth multi-frame pass-by without oscillation, steering deflection, and zero foot-Y sinking across full squat cycles.
- `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.
