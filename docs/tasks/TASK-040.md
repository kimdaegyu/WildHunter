# TASK-040: Boss Body Penetration Prevention — Multi-Circle Hard Barrier, CC Push-Out & Full Camera Fade

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(exact pure geometry formulas, multi-circle push-out algorithm, velocity projection, and adapter touchpoints are explicitly defined below)*
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE
- **Pillar**: BossAction (Phase 4.6 Polish — Playtest Video Fixes #3 & #4)

## 1. Goal (1-2 sentences)
Eliminate players clipping or getting trapped inside the boss's hollow 3D mesh (especially during knockback/knockdown CC and boss Stunned/KnockedDown collapse) by enforcing a continuous multi-circle horizontal exclusion barrier (minimum 3.0 studs, scaled to actual boss torso dimensions) with tangential sliding and upgrading close-range boss camera fade to 100% transparency across torso/head parts.

## 2. Scope & Files
### Modify — Pure Logic (`--!strict`, ZERO Roblox globals)
- `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau`
  - Update `BossPoseRules.MAX_CAMERA_FADE` from `0.78` to `1.0` so a camera entering a boss part never sees the hollow interior shell.
  - Extend `BossPoseRules.computeBossCoreRadius(standingFootOffset: number?, torsoHalfExtent: number?): number`:
    - Preserves existing 1-arg behavior when `torsoHalfExtent == nil` (`clamp(standingFootOffset * 0.45, 2.5, 6.0)` or `DEFAULT_CORE_RADIUS = 4.5`).
    - When `torsoHalfExtent` is a finite positive number, computes `math.clamp(math.max(footEstimate, torsoHalfExtent + 1.1), 3.0, 6.2)` so the barrier always exceeds the boss's real physical torso radius plus player half-width, with a hard minimum floor of `3.0` studs (and capped at `6.2` studs so all melee moves including DualBlades `9.0` and Tackle `8.5` connect cleanly from outside the barrier).
  - Add `BossPoseRules.computeMultiCirclePushout(playerX: number, playerZ: number, circles: { PushCircle }, allowPassThrough: boolean?): (number, number, boolean)`:
    - Iterates `2` passes over up to 4 valid `{ x, z, radius }` circles (e.g. `HumanoidRootPart`, `UpperTorso`, collapsed `Head`), projecting `(playerX, playerZ)` radially outside every violated circle.
  - Add `BossPoseRules.stripInwardVelocity(vx: number, vz: number, playerX: number, playerZ: number, centerX: number, centerZ: number): (number, number)`:
    - Removes only the velocity component pointing inward toward `(centerX, centerZ)` when moving toward the boss, preserving tangential movement so players smoothly slide around the boss perimeter without jitter or fling.
  - Add `BossPoseRules.resolveMultiPointCameraFadeAlpha(camX: number, camY: number, camZ: number, spheres: { CameraFadeSphere }): number`:
    - Evaluates `resolveCameraCoreFadeAlpha` against each valid `{ x, y, z, innerRadius, outerRadius }` sphere and returns the maximum alpha in `[0, MAX_CAMERA_FADE]`.

### Modify — Server & Client Adapters
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
  - In `adoptPrefab`: measure `torsoHalfExtent` from `LowerTorso` / `UpperTorso` / `Torso` (prefer `LowerTorso` XZ half-extent since the player stands at pelvis/waist level, blended with `UpperTorso * 0.9` so oversized torsos don't clip: `math.max(lowerHalf, upperHalf * 0.9)`).
  - Pass `(footOffset, torsoHalfExtent)` into `BossPoseRules.computeBossCoreRadius(footOffset, torsoHalfExtent)` when setting `model:SetAttribute("BossCoreRadius", ...)`.
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
  - **Upgrade `Present.applyBossSoftBody` into an unconditional Hard Multi-Circle Barrier**:
    - **NEVER skip when `ccState.phase ~= "None"`!** (Fixes the exact bug where player knockback/knockdown disabled push-out and dropped the player straight inside the boss's belly.)
    - **NEVER allow dodging straight into the boss center** (`allowPassThrough = false`): players slide tangentially around the boss perimeter during dodge instead of ending i-frames trapped inside the mesh.
    - Build live `circles: { BossPoseRules.PushCircle }` from the boss:
      1. `bossRoot` at `(bossRoot.Position.X, bossRoot.Position.Z)` with `radius = math.max(3.0, Present.readBossCoreRadius(boss))`.
      2. `UpperTorso` (if found and `BasePart`): `(pos.X, pos.Z)` with `radius = math.clamp(math.max(size.X, size.Z) * 0.5 + 0.7, 3.0, 5.8)` (catches forward-leaning attacks and Stunned/KnockedDown collapse!).
      3. `Head` (if found, `BasePart`, and `head.Position.Y <= rootPart.Position.Y + 5.5` — i.e. lowered/collapsed to player height): `(pos.X, pos.Z)` with `radius = math.clamp(math.max(size.X, size.Z) * 0.5 + 0.5, 2.5, 4.2)`.
    - Apply **immediate hard clamp** (`rootPart.CFrame = rootPart.CFrame + Vector3.new(nextX - rootPos.X, 0, nextZ - rootPos.Z)`) — no sluggish exponential blend that allows temporary penetration!
    - Call `Present.applyBossSoftBody` **AFTER** `applyMovement` / CC velocity step in `RenderStepped`, and when `pushed == true`, also apply `BossPoseRules.stripInwardVelocity` to `rootPart.AssemblyLinearVelocity` (XZ only, preserving Y velocity) against the nearest violated circle center so physics velocity never pushes the player back inside on the next physics sub-step!
  - **Upgrade `Present.updateBossCameraFade`**:
    - Collect up to 3 fade spheres: `bossRoot`, `UpperTorso` (if present), and `Head` (if present), with `innerRadius = partRadius * 0.95` and `outerRadius = partRadius * 1.65`.
    - Compute alpha via `BossPoseRules.resolveMultiPointCameraFadeAlpha(...)` so if the camera approaches ANY part of a standing or collapsed boss, the boss smoothly fades all the way to `1.0` (completely invisible, zero hollow mesh interior visible).

- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/VfxManager.luau` *(targeted TASK-039 review fix — `playSlashArc` Beam math only)*
  - Fix Roblox `Beam` attachment orientation & curve formula in `placeArcAttachments` / `playSlashArc`:
    - Use **3 attachments** (`ARC_ATTACHMENTS = 3`: Start `-halfArc`, Mid `0`, End `+halfArc`) producing **2 seamless curved segments** per layer (`AuraBeam` + `CoreBeam`, `Segments = 14`), eliminating interior transparency seams.
    - Orient each attachment with **`Axis` (local X) = arc `tangent`** (`Vector3.new(math.cos(angle), 0, math.sin(angle))`) and **`SecondaryAxis` (local Y = Beam width direction) = `radial`** (`Vector3.new(math.sin(angle), 0, -math.cos(angle))`), via `CFrame.fromMatrix(pos, tangent, radial)`. (In Roblox `Beam`, `P1 = P0 + Att0.Axis * CurveSize0`, `P2 = P3 - Att1.Axis * CurveSize1`, and with `FaceCamera = false` width spans along `SecondaryAxis` — this makes a true flat crescent blade wave lying in the slash plane instead of a radial S-curve vertical wall!)
    - Use exact circular cubic Bézier handle length `curve = (4 / 3) * radius * math.tan(slice * 0.25)` for both `CurveSize0` and `CurveSize1`.
    - Segment 1 (`Start -> Mid`): `Width0 = 0.06`, `Width1 = ribbonWidth`, `Transparency = NumberSequence({ (0, 1), (0.28, body), (1, body) })`.
    - Segment 2 (`Mid -> End`): `Width0 = ribbonWidth`, `Width1 = 0.06`, `Transparency = NumberSequence({ (0, body), (0.72, body), (1, 1) })`.
    - Result: seamless razor-sharp crescent blade with zero middle gap and exact circular sweep.

### Modify — Tests
- `tests/unit/BossPoseAndFeel.spec.luau`
  - Update `MAX_CAMERA_FADE` assertion from `0.78` to `1.0`.
  - Add unit tests for:
    - `computeBossCoreRadius` with 2nd arg `torsoHalfExtent` (3.0 floor, AshWyvern ~5.7–6.2 range, cap 6.2, `NaN`/`Inf`/negative guards).
    - `computeMultiCirclePushout` (single circle, overlapping collapsed torso + root circles, `allowPassThrough`, coincident center, empty/invalid circles).
    - `stripInwardVelocity` (inward velocity stripped to tangential slide, outward velocity preserved untouched, zero distance/NaN guards).
    - `resolveMultiPointCameraFadeAlpha` (picks highest alpha among multiple spheres, returns `1.0` inside closest sphere, empty/invalid guards).

### Out of Scope (Do NOT touch)
- `SoundManager.luau`, `SoundVoiceBudget.luau`, `VfxContractRules.luau`, `CombatFeelRules.luau` (already completed in `TASK-039`).
- Any functions in `VfxManager.luau` outside `playSlashArc` / its private arc helpers (`ARC_ATTACHMENTS`, `placeArcAttachments`, `slashBeamTransparency`).
- Any `.xlsx` or `.txt` files.
- `src/ServerStorage/Prefabs/Boss_AshWyvern.rbxmx`.

## 3. Reference (Optional — KDS Reuse)
- None required; extends existing `BossPoseRules.luau` and `CombatController.client.luau` directly.

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau`
```luau
export type PushCircle = {
	x: number,
	z: number,
	radius: number,
}

export type CameraFadeSphere = {
	x: number,
	y: number,
	z: number,
	innerRadius: number,
	outerRadius: number,
}

-- Constants
BossPoseRules.MAX_CAMERA_FADE = 1.0
BossPoseRules.MIN_TORSO_BARRIER_RADIUS = 3.0
BossPoseRules.MAX_TORSO_BARRIER_RADIUS = 6.2

-- 1-arg call keeps existing behavior: clamp(standingFootOffset * 0.45, 2.5, 6.0) or 4.5.
-- 2-arg call with positive finite torsoHalfExtent:
--   footEstimate = if standingFootOffset valid > 0 then standingFootOffset * 0.45 else 0
--   return math.clamp(math.max(footEstimate, torsoHalfExtent + 1.1), 3.0, 6.2)
function BossPoseRules.computeBossCoreRadius(standingFootOffset: number?, torsoHalfExtent: number?): number

-- Runs 2 passes over `circles`, applying computeSoftBodyPushout against each valid circle (radius > 0).
-- Returns (nextX, nextZ, wasPushed). Invalid inputs or allowPassThrough == true return (playerX, playerZ, false).
function BossPoseRules.computeMultiCirclePushout(
	playerX: number,
	playerZ: number,
	circles: { PushCircle },
	allowPassThrough: boolean?
): (number, number, boolean)

-- Let n = unit vector from (centerX, centerZ) -> (playerX, playerZ).
-- dot = vx * n.x + vz * n.z.
-- If dot < 0 (moving inward toward center), returns (vx - dot * n.x, vz - dot * n.z).
-- Otherwise (moving outward/tangentially or invalid inputs / coincident point), returns (vx, vz) unchanged.
function BossPoseRules.stripInwardVelocity(
	vx: number,
	vz: number,
	playerX: number,
	playerZ: number,
	centerX: number,
	centerZ: number
): (number, number)

-- Returns max(resolveCameraCoreFadeAlpha(cam, sphere)) across all spheres in [0, MAX_CAMERA_FADE].
-- Returns 0 if cam coords are non-finite or spheres is empty.
function BossPoseRules.resolveMultiPointCameraFadeAlpha(
	camX: number,
	camY: number,
	camZ: number,
	spheres: { CameraFadeSphere }
): number
```

### 4.2 Edge Cases & Safety Rules
1. **No Arena Wall Trap**: Hard push-out only adjusts XZ position directly; do not modify Y or pitch/roll of `rootPart.CFrame`. Preserve `rootPart.CFrame.Rotation` (`rootPart.CFrame = rootPart.CFrame + Vector3.new(dx, 0, dz)`).
2. **Dead / Anchored Safety**: Still skip `applyBossSoftBody` if `humanoid.Health <= 0` or `rootPart.Anchored == true` or `math.abs(rootPos.Y - bossPos.Y) > C.BOSS_SOFT_BODY_MAX_DY`.
3. **CC Compatibility**: When `ccState.phase ~= "None"` (e.g. `Knockback`, `Launched`, `KnockedDown`), still run `applyBossSoftBody` AFTER the CC velocity step so the player is pushed outside the boss perimeter even while airborne or downed, and only strip inward XZ velocity while keeping `velocityY` intact.
4. **No Allocation Churn**: Cache or reuse lightweight local tables (3 elements max) cleanly; avoid calling `GetDescendants()` every frame inside `applyBossSoftBody` or `updateBossCameraFade` — cache `bossUpperTorso` and `bossHead` references when `boss ~= bossFadeModel` (same invalidation cycle as `bossFadeParts`)!

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `BossPoseRules.luau` exports `computeMultiCirclePushout`, `stripInwardVelocity`, `resolveMultiPointCameraFadeAlpha`, extended `computeBossCoreRadius`, and `MAX_CAMERA_FADE = 1.0`, with `--!strict` and zero Roblox globals.
- [ ] `DungeonRuntimeAdapter.luau` measures `torsoHalfExtent` on boss prefabs and sets `BossCoreRadius` using the 2-arg `computeBossCoreRadius`.
- [ ] `CombatController.client.luau` enforces unconditional multi-circle hard push-out (active during CC and dodge), strips inward XZ velocity on contact, and fades boss visuals to `1.0` against the closest of root/torso/head.
- [ ] `tests/unit/BossPoseAndFeel.spec.luau` passes all updated and new unit tests.
- [ ] `VfxManager.luau` `playSlashArc` uses 3-attachment tangent-`Axis` / radial-`SecondaryAxis` cubic Bézier `Beam`s (`curve = (4/3) * r * tan(slice/4)`) with seamless midpoint transparency (no interior gap, flat in slash plane).
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossPose` exits `0` (`stylua` + `selene` + content-check + `lune`).

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-040.md and implement strictly within its Scope & Files and Data Contracts (including the targeted VfxManager.luau playSlashArc Beam orientation fix).
Do NOT modify anything listed under Out of Scope (SoundManager, SoundVoiceBudget, VfxContractRules, CombatFeelRules, Excel/.txt files, or Boss_AshWyvern.rbxmx).
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossPose` until exit 0, then report changed files and test summary concisely.
```
