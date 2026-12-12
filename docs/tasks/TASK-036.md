# TASK-036: 60Hz Boss Movement Smoothing, Soft-Body Anti-Clip, Mesh DoubleSided & Arena Readability

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(all pure formulas, exact file touchpoints, and edge-case guards are explicitly specified below — no architectural guesswork required)*
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` hits unexpected server/client transform jitter or verification failure after 1 retry.
- **Status**: DONE
- **Pillar**: BossAction (Phase 4.6 Polish — Playtest Video Fixes #1 & #2)

## 1. Goal (1-2 sentences)
Eliminate 10Hz teleport-stuttering during boss lunges/turns by decoupling 10Hz domain ticks from 60Hz `Heartbeat` boss transform smoothing, and prevent players/cameras from seeing hollow boss interiors by enabling `DoubleSided = true` on boss `MeshPart`s, adding soft-body core push-out (with dodge i-frame pass-through), applying camera-proximity `LocalTransparencyModifier`, toning down the red arena barrier, and hiding external gate billboards during active boss combat.

## 2. Scope & Files
### Modify — Pure Logic (`--!strict`, ZERO Roblox globals)
- `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau`
  - Add pure, deterministic helpers:
    - `BossPoseRules.computeBossCoreRadius(standingFootOffset: number?): number`
    - `BossPoseRules.stepSmoothedBossTransform(current: BossRenderTransform, target: BossRenderTransform, dt: number, config: BossSmoothingConfig?): BossRenderTransform`
    - `BossPoseRules.computeSoftBodyPushout(playerX: number, playerZ: number, bossX: number, bossZ: number, minRadius: number, allowPassThrough: boolean?): (number, number, boolean)`
    - `BossPoseRules.resolveCameraCoreFadeAlpha(camX: number, camY: number, camZ: number, bossX: number, bossY: number, bossZ: number, innerRadius: number, outerRadius: number): number`

### Modify — Server & Client Adapters
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
  - **60Hz Transform Smoothing**: Keep `DungeonRuntimeDomain.stepFloor` on `STEP_SEC = 0.1`, updating logical targets (`targetX/Y/Z/Yaw/Pitch/Roll`) in `updateBossTargets(visual, dt)`, and apply `BossPoseRules.stepSmoothedBossTransform` on **every `RunService.Heartbeat` frame** via `renderBossTransform(visual, dt)` so lunges, turns, and knockdown/getup Y-drops move smoothly at 60Hz instead of jumping at 10Hz. Snap render state immediately on initial spawn, `BossRespawned`, and `BossReset`.
  - **`DoubleSided = true` & `BossCoreRadius` Attribute**: In `adoptPrefab`, set `descendant.DoubleSided = true` on all `MeshPart` descendants (prevents back-face culled holes at Blender tail-split/Avatar Setup seams) and set `model:SetAttribute("BossCoreRadius", BossPoseRules.computeBossCoreRadius(footOffset))` (also set fallback attribute in `buildWhiteboxBoss`).
  - **Arena Barrier Tone-Down**: In `applyBarrier`, tone down the whitebox active barrier from bright `CRIMSON` (`Transparency = 0.45`, `Neon`) to a muted translucent arcane wall (`Color3.fromRGB(72, 24, 52)`, `Transparency = 0.72`, `Material = Enum.Material.ForceField`) so red/amber attack telegraphs and boss silhouettes stand out clearly.
  - **Hide External Gate Signs During Combat**: Track `BossGateStatus` and `BossInfoSignLabel` `BillboardGui`s on `FloorVisual` and set `gui.Enabled = not runtime.session.bossEncounterActive` in `refreshFloorVisual` so outside signs never bleed through the arena wall during battle.
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
  - **Soft-Body Push-Out**: In the existing client per-frame loop (`RenderStepped` / `Heartbeat`), when a live boss exists on the player's floor (`findLiveBoss`), read `BossCoreRadius` attribute (fallback `4.8`) and call `BossPoseRules.computeSoftBodyPushout` with the player's current XZ, boss XZ, and `allowPassThrough = isLocalDodgeInvulnerable()`. When pushed (`pushed == true`), smoothly adjust `HumanoidRootPart.CFrame` XZ outward (preserving Y, rotation, and arena bounds; never touch anchored/dead/knockback-launched states awkwardly — skip while player is dead).
  - **Camera Core Anti-Clipping**: In `RenderStepped`, compute `alpha = BossPoseRules.resolveCameraCoreFadeAlpha(camPos..., bossCenter..., coreRadius * 0.9, coreRadius * 1.55)` and apply `part.LocalTransparencyModifier = alpha` to the boss's visible body `BasePart`/`MeshPart` descendants (skipping invisible hitboxes whose `Transparency >= 0.99`), restoring `0` immediately when the camera moves away or the boss changes/dies.

### Modify — Tests
- `tests/unit/BossPoseAndFeel.spec.luau`
  - Add pure Lune unit tests for `computeBossCoreRadius`, `stepSmoothedBossTransform`, `computeSoftBodyPushout`, and `resolveCameraCoreFadeAlpha`.

### Out of Scope (Do NOT touch)
- Telegraph pad visuals / fill-up progress / Cone mesh (`TASK-037`).
- Tail sever mesh visual / boss death slow-motion (`TASK-037`).
- Hit Flash, slash arc VFX, charge stage VFX, or new SFX keys (`TASK-038`).
- `SoundDataSheet.xlsx`, `MonsterDataSheet.xlsx`, `BossPartDataSheet.xlsx`, `WeaponMoveDataSheet.xlsx`, or `Boss_AshWyvern.rbxmx`.
- Boss AI chase/walk state machine changes (`BossCombatFSM.luau` stays untouched in this ticket).

## 3. Reference (KDS Reuse)
- From `docs/kds-index.md`: `docs\Unit-Motion-Smoothing.ko.md` & `src\ReplicatedStorage\Shared\Util\CollisionRules.luau` (reference only for exponential damping and lightweight radial separation — do NOT port KDS dependencies).

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau`
```luau
export type BossRenderTransform = {
	x: number,
	y: number,
	z: number,
	yaw: number,
	pitchDeg: number,
	rollDeg: number,
}

export type BossSmoothingConfig = {
	posRate: number?, -- default 18 (1/s exponential damping; ~84% convergence in 0.1s)
	yRate: number?, -- default 14 (smooth knockdown drop & getup rise)
	yawRate: number?, -- default 12 (smooth shortest-angle turn)
	tiltRate: number?, -- default 14
	snapDistance: number?, -- default 35 (studs; immediate snap on respawn/reset)
}

-- Derives soft-body horizontal push-out radius from standing footOffset (clamped [2.5, 6.0], default 4.5).
-- For Boss_AshWyvern (footOffset ~10.8), returns ~4.86 studs.
function BossPoseRules.computeBossCoreRadius(standingFootOffset: number?): number

-- Framerate-independent exponential damping from `current` toward `target` over `dt` seconds.
-- Never mutates `current` or `target`.
function BossPoseRules.stepSmoothedBossTransform(
	current: BossRenderTransform,
	target: BossRenderTransform,
	dt: number,
	config: BossSmoothingConfig?
): BossRenderTransform

-- Pushes a player horizontally outside the boss's core cylinder (`minRadius`) so they cannot clip inside
-- the boss body. Returns (nextX, nextZ, wasPushed). Skips push-out when `allowPassThrough == true` (dodge i-frames).
function BossPoseRules.computeSoftBodyPushout(
	playerX: number,
	playerZ: number,
	bossX: number,
	bossZ: number,
	minRadius: number,
	allowPassThrough: boolean?
): (number, number, boolean)

-- Computes LocalTransparencyModifier alpha in [0, 0.78] as the camera approaches or enters the boss torso core.
-- Returns 0 outside `outerRadius`, MAX_CAMERA_FADE (0.78) inside `innerRadius`, linear ramp in between.
function BossPoseRules.resolveCameraCoreFadeAlpha(
	camX: number,
	camY: number,
	camZ: number,
	bossX: number,
	bossY: number,
	bossZ: number,
	innerRadius: number,
	outerRadius: number
): number
```

### 4.2 Exact Rules & Edge Cases
1. **`computeBossCoreRadius(standingFootOffset)`**:
   - If `standingFootOffset` is `nil`, non-finite, or `<= 0`, return `4.5`.
   - Otherwise return `math.clamp(standingFootOffset * 0.45, 2.5, 6.0)`.
2. **`stepSmoothedBossTransform(current, target, dt, config)`**:
   - Clamp `dt` to `[0, 0.25]` (if non-finite or `<= 0`, return a clean copy of `current` unless any field of `current` is non-finite, in which case snap to `target`).
   - Compute 3D distance `dist` between `(current.x, current.y, current.z)` and `(target.x, target.y, target.z)`. If `dist >= snapDistance` (default `35`), return a clean copy of `target` (instant snap for respawn/reset).
   - Use framerate-independent damping `alpha = 1 - math.exp(-rate * dt)` per channel (`posRate` for X/Z, `yRate` for Y, `yawRate` for `yaw` via shortest angular delta `((target.yaw - current.yaw + pi) % (2*pi)) - pi`, `tiltRate` for `pitchDeg`/`rollDeg`).
   - If `abs(target - next) < 1e-4`, snap that channel to `target` to avoid infinite asymptotic micro-writes.
3. **`computeSoftBodyPushout(...)`**:
   - If `allowPassThrough == true`, or `minRadius <= 0`, or any input is non-finite: return `playerX, playerZ, false`.
   - Compute `dx = playerX - bossX`, `dz = playerZ - bossZ`, `distSq = dx*dx + dz*dz`.
   - If `distSq >= minRadius * minRadius`: return `playerX, playerZ, false`.
   - If `distSq < 1e-8` (player dead-center on boss): push deterministically along `+Z` (`bossX, bossZ + minRadius, true`).
   - Otherwise normalize `(dx, dz)` and return `bossX + (dx / dist) * minRadius, bossZ + (dz / dist) * minRadius, true`.
4. **`resolveCameraCoreFadeAlpha(...)`**:
   - `MAX_CAMERA_FADE = 0.78`.
   - If any input is non-finite or `outerRadius <= 0`: return `0`.
   - Clamp `inner = math.clamp(innerRadius, 0, outerRadius)`.
   - Compute 3D distance `d` from camera to boss core center.
   - If `d >= outerRadius`: return `0`.
   - If `d <= inner` or `outerRadius - inner < 1e-6`: return `MAX_CAMERA_FADE`.
   - Linear ramp: `t = (outerRadius - d) / (outerRadius - inner)` -> return `t * MAX_CAMERA_FADE`.
5. **Server 60Hz Loop Wiring (`DungeonRuntimeAdapter.luau`)**:
   - In `RunService.Heartbeat`, call `renderBossTransform(floorVisual, dt)` for every occupied floor **every frame** (outside the `while stepAccumulator >= STEP_SEC` loop!), right alongside `animateBossDecor`.
   - Keep `updateBossTargets(visual, STEP_SEC)` inside `stepFloor` so domain lunge distances, phase poses, animation playback (`playBossClip`), and `measureAnimatedGroundSample` continue executing deterministically on each domain tick and write into `visual.targetX / targetY / targetZ / targetYaw / targetPitchDeg / targetRollDeg`.
   - IMPORTANT: Because `renderBossTransform` moves `visual.bossRoot.CFrame` smoothly toward `targetY` over ~0.15s, ensure `measureAnimatedGroundSample(visual)` remains invariant to `root.Position.Y` (it already computes `rootY - minY`, so it stays oscillation-free!).
   - On `BossRespawned` / `BossReset` and initial `adoptPrefab` / `buildWhiteboxBoss`, snap both `target*` and `render*` transforms together so the boss never glides from its death spot back to spawn.
6. **Client Soft-Body & Camera Wiring (`CombatController.client.luau`)**:
   - Soft-body push-out must ONLY run when the local character is alive (`humanoid.Health > 0`), `HumanoidRootPart` is not anchored, and player vertical distance `math.abs(root.Position.Y - bossRoot.Position.Y) <= 18` (same arena floor).
   - Never overwrite `HumanoidRootPart.AssemblyLinearVelocity.Y` (keep jumping/gravity intact); only nudge horizontal XZ position (blended smoothly or direct radial clamp to `bossCoreRadius`).
   - Camera fade must reset `LocalTransparencyModifier = 0` on the previously tracked boss model whenever `findLiveBoss` returns `nil` or a different boss model (prevents stuck translucent boss after leaving arena or dying).

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `BossPoseRules.luau` exports `computeBossCoreRadius`, `stepSmoothedBossTransform`, `computeSoftBodyPushout`, and `resolveCameraCoreFadeAlpha` with `--!strict` and **zero** Roblox engine globals.
- [x] `DungeonRuntimeAdapter.luau` renders boss `CFrame` every `Heartbeat` (60Hz) via `stepSmoothedBossTransform`, snaps on spawn/respawn/reset, sets `DoubleSided = true` on boss `MeshPart`s, tones down the active arena barrier, and hides external gate billboards during active boss encounters.
- [x] `CombatController.client.luau` applies soft-body push-out (respecting dodge i-frames) and `LocalTransparencyModifier` camera core fade with clean reset on boss exit/death.
- [x] `tests/unit/BossPoseAndFeel.spec.luau` tests all 4 new pure functions (happy paths, 60Hz convergence, `±π` yaw wrap, respawn snap, dead-center pushout, i-frame pass-through, camera fade ramp, `NaN`/Inf guards).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossPose` exits `0` (`stylua` + `selene` + content-check + `lune`).
- [x] No new failures introduced in `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` *(note: ignore any pre-existing unrelated sheet test diffs outside this ticket's scope)*.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-036.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (Excel sheets, BossCombatFSM, telegraphs, VFX/SFX).
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossPose` until exit 0, then report changed files and test summary concisely.
```
