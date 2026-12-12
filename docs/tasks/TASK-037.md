# TASK-037: Telegraph Cone & Fill-Up Visuals, Physical Tail Sever, and Boss Death Slow-Motion

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(all pure formulas, exact WedgePart cone geometry, tail-sever clone cleanup, corpse-fade timing, and client slow-mo hooks are explicitly specified below — no architectural guesswork required)*
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` hits unexpected server/client desync or verification failure after 1 retry.
- **Status**: DONE
- **Pillar**: BossAction (Phase 4.6 Polish — Playtest Video Fixes #3, #4 & #5)

## 1. Goal (1-2 sentences)
Upgrade boss attack telegraphs to render true wedge-fan Cone shapes with 60Hz 2-layer fill-up progress so players can time dodges and tackles accurately, add physical tail severing (hiding the boss's `Tail` mesh and spawning a tumbling severed-tail debris piece on break), and hold the dying boss corpse through its death animation with a Monster Hunter-style boss-kill finish slow-motion.

## 2. Scope & Files
### Modify — Pure Logic (`--!strict`, ZERO Roblox globals)
- `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau`
  - Add pure, deterministic helpers:
    - `BossPoseRules.computeTelegraphFillProgress(elapsedSec: number, durationSec: number): number`
    - `BossPoseRules.computeConeFanSegments(radius: number, halfAngleDeg: number, segmentCount: number?): { ConeFanSegment }`
    - `BossPoseRules.shouldHideBrokenPartMesh(breakPartId: string?, isBroken: boolean?): boolean`
    - `BossPoseRules.computeSeveredTailImpulse(bossYaw: number, tailX: number, tailZ: number, bossX: number, bossZ: number): (number, number, number)`
- `src/ReplicatedStorage/Shared/Rules/CombatFeelRules.luau`
  - Add pure, deterministic helpers:
    - `CombatFeelRules.getBossKillSlowMo(reducedVfx: boolean?): BossKillSlowMoSpec`
    - `CombatFeelRules.computeCorpseFadeTransparency(elapsedDeadSec: number, holdSec: number?, fadeSec: number?, baseTransparency: number?): number`

### Modify — Server & Client Adapters
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
  - **2-Layer Telegraph + True Cone Fan + 60Hz Fill-Up**:
    - Replace single `pad: BasePart` in `TelegraphVisual` with a `Model`/`Folder` container holding `baseParts` (translucent outline/max-reach ground layer) and `fillParts` (inner expanding layer driven at 60Hz in `Heartbeat` by `BossPoseRules.computeTelegraphFillProgress`).
    - For `spec.shape == "Cone"`, build a gap-free, zero-overdraw pizza fan using paired horizontal `WedgePart`s driven by `BossPoseRules.computeConeFanSegments` (so `ClawSwipe` 110° and `TailSweep` 180° match `DungeonLayoutRules.isPointInTelegraph` visually instead of rendering as rectangles).
    - On `BossHitStart` (`damageTelegraph`), snap fill progress to `1`, flash `fillParts` to `CRIMSON` (`Transparency = 0.12`), and rebuild geometry if a mid-telegraph part break shrank `spec.radius`.
  - **Physical Tail Sever**:
    - Track `baseCanQuery: boolean` and `wasBroken: boolean` on `BreakVisual`, and `severedDebris: { SeveredDebrisVisual }` on `FloorVisual`.
    - In `reconcileBreaks`, consult `BossPoseRules.shouldHideBrokenPartMesh(partId, broken)`. When `Tail` is broken, hide its mesh (`Transparency = 1`, `CanQuery = false`) — NEVER hide `Head`, `Back`, or `Leg` meshes.
    - On the single `false -> true` transition for `partId == "Tail"` while the boss is alive, clone `entry.part` into a detached physical debris piece (`SeveredTail`), strip all joints (`Motor6D`, `Weld`, `WeldConstraint`), `BreakFx`, scripts, and combat attributes (`BreakPartId`, `HitZone`, `HitZoneMult`, `PartBroken`), enable `CanCollide = true`, `Anchored = false`, `Massless = false`, `CanQuery = false`, `CanTouch = false`, launch it with `BossPoseRules.computeSeveredTailImpulse`, fade it out over its final 2s (total lifetime `12s`), and destroy it on expiry or on `BossRespawned` / `BossReset` / `cleanup`.
    - In `animateBossDecor`, skip `tailMotors` sway while `runtime.boss.parts.Tail` is broken.
  - **Boss Death Corpse Hold + Finish Broadcast**:
    - Include `bossKilled = outcome.bossKilled == true` in `broadcastBossHit` (`CombatEvent` payload).
    - Track `bossDiedAt: number?` and `deathSlowMoActive: boolean` on `FloorVisual`. When `outcome.bossKilled` is true, record `visual.bossDiedAt = now`, clear any active telegraph, set `bossModel:SetAttribute("Alive", false)` and disable `nameGui` + `CanQuery` on break parts immediately so players cannot hit the corpse, and play the death clip at `0.22x` speed during the first `0.55s` (`AnimationDriver.setSpeed`) before restoring `1.0x`.
    - During `Heartbeat` / `refreshFloorVisual`, instead of hiding the boss immediately at `elapsed = 0`, apply `CombatFeelRules.computeCorpseFadeTransparency(now - bossDiedAt, 2.6, 0.9, entry.baseTransparency)` to `bodyParts` and intact `breakParts` (still respecting `shouldHideBrokenPartMesh` for a severed tail) until `elapsed >= 3.5s` (`Transparency = 1`). Reset `bossDiedAt = nil` and restore `CanQuery` on `BossRespawned` / `BossReset`.
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
  - In `onCombatEvent`, when `body.bossKilled == true`:
    - Call `CombatFeelRules.getBossKillSlowMo(settings.reducedVfx)`.
    - Trigger dramatic boss-kill finish feedback for the local attacker (and nearby witnesses within `90` studs of `(x, y, z)`): apply `applyBossKillSlowMo(slowMo)` (using `slowMo.durationSec` and `slowMo.animTimeScale` cleanly without clamping down to normal hitstop's `0.16s` cap), trigger `CameraShakeDriver.triggerPreset(slowMo.shakePreset)` and `CameraShakeDriver.triggerFovPunch(slowMo.shakePreset)`, and play `SoundManager.playCue("BossPartBreak", { position = position, volumeMult = 1.15 })`.
    - Ensure slow-motion restores animation speed and combat stepping reliably when `hitstopUntil` expires, on `CharacterAdded`, and on `cleanup`.

### Modify — Tests
- `tests/unit/BossPoseAndFeel.spec.luau`
  - Add pure Lune unit tests for `computeTelegraphFillProgress`, `computeConeFanSegments`, `shouldHideBrokenPartMesh`, and `computeSeveredTailImpulse`.
- `tests/unit/CombatFeelRules.spec.luau`
  - Add pure Lune unit tests for `getBossKillSlowMo` and `computeCorpseFadeTransparency`.

### Out of Scope (Do NOT touch)
- Hit Flash (`Highlight` white blink), slash arc VFX, charge stage VFX, or new SFX keys (`TASK-038`).
- Any Excel sheets or `.txt` tables (`SoundDataSheet`, `MonsterDataSheet`, `BossPartDataSheet`, `BossPatternDataSheet`, `WeaponMoveDataSheet`).
- `src/ServerStorage/Prefabs/Boss_AshWyvern.rbxmx`.
- `BossCombatFSM.luau` and `DungeonRuntimeDomain.luau`.

## 3. Reference (Optional — KDS Reuse)
- None required (builds directly on WildHunter's existing `BossPoseRules`, `CombatFeelRules`, `AnimationDriver`, and `CameraShakeDriver`).

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau`
```luau
export type ConeFanSegment = {
	angleRad: number, -- center angle of this slice relative to forward (+Z) in [-halfAngleRad, +halfAngleRad]
	halfChord: number, -- radius * sin(sliceHalfAngle)
	apothem: number, -- radius * cos(sliceHalfAngle)
}

-- Linear fill progress in [0, 1] from elapsedSec / durationSec.
-- Returns 1 if durationSec <= 0 (or non-finite) and elapsedSec >= 0; returns 0 if elapsedSec is non-finite or <= 0.
function BossPoseRules.computeTelegraphFillProgress(elapsedSec: number, durationSec: number): number

-- Splits a circular sector (radius, halfAngleDeg in (0, 180]) into N equal slices for gap-free WedgePart pairs.
-- Default N = math.clamp(math.ceil((halfAngleDeg * 2) / 18), 3, 12).
-- Returns empty table {} if radius <= 0, halfAngleDeg <= 0, or any required input is non-finite.
function BossPoseRules.computeConeFanSegments(
	radius: number,
	halfAngleDeg: number,
	segmentCount: number?
): { ConeFanSegment }

-- Returns true ONLY when breakPartId == "Tail" and isBroken == true.
-- Head, Back, and Leg meshes stay visible on the rig when broken (only their seal VFX hides).
function BossPoseRules.shouldHideBrokenPartMesh(breakPartId: string?, isBroken: boolean?): boolean

-- Computes deterministic initial launch velocity (vx, vy, vz) in studs/sec for a severed tail debris mesh.
-- Pushes outward along (tail - boss) XZ (falling back to boss backward vector from bossYaw if coincident)
-- at horizontal speed 12 studs/s and upward speed 14 studs/s.
function BossPoseRules.computeSeveredTailImpulse(
	bossYaw: number,
	tailX: number,
	tailZ: number,
	bossX: number,
	bossZ: number
): (number, number, number)
```

### 4.2 `src/ReplicatedStorage/Shared/Rules/CombatFeelRules.luau`
```luau
export type BossKillSlowMoSpec = {
	durationSec: number,
	animTimeScale: number,
	cameraFovDeltaDeg: number,
	shakePreset: CameraShakePreset,
}

-- Returns boss-kill finish slow-motion parameters.
-- Normal: durationSec = 0.55, animTimeScale = 0.12, cameraFovDeltaDeg = -5.5, shakePreset = "Ultra".
-- reducedVfx == true: durationSec = 0.25, animTimeScale = 0.25, cameraFovDeltaDeg = -2.2, shakePreset = "Medium".
function CombatFeelRules.getBossKillSlowMo(reducedVfx: boolean?): BossKillSlowMoSpec

-- Computes boss corpse Transparency in [baseTransparency, 1] over time after death.
-- Defaults: holdSec = 2.6, fadeSec = 0.9, baseTransparency = 0.
-- Holds at baseTransparency for elapsedDeadSec <= holdSec, linearly fades to 1 over fadeSec,
-- and returns 1 for elapsedDeadSec >= holdSec + fadeSec.
-- Non-finite or negative elapsedDeadSec returns clamped baseTransparency.
function CombatFeelRules.computeCorpseFadeTransparency(
	elapsedDeadSec: number,
	holdSec: number?,
	fadeSec: number?,
	baseTransparency: number?
): number
```

### 4.3 Exact Rules, Geometry & Edge Cases
1. **WedgePart Cone Fan Geometry (`DungeonRuntimeAdapter.luau`)**:
   - Each `ConeFanSegment` produces **2 `WedgePart`s** (right half + left half) with zero overlap at the apex and zero seams between slices:
     - `Size = Vector3.new(thickness, math.max(0.05, seg.halfChord), math.max(0.05, seg.apothem))` (base `thickness = 0.08`, fill `thickness = 0.10`).
     - Let `baseCf = CFrame.lookAt(Vector3.new(originX, y, originZ), Vector3.new(originX + flat.X, y, originZ + flat.Z))`.
     - Remember `CFrame.lookAt` aims `-Z` forward, while a `WedgePart` slopes from `-Z` (thin apex) to `+Z` (thick outer chord), so rotate each slice by `angleRad + math.pi`:
       - `sliceCf = baseCf * CFrame.Angles(0, seg.angleRad + math.pi, 0)`
       - Right wedge: `sliceCf * CFrame.new(seg.halfChord * 0.5, 0, seg.apothem * 0.5) * CFrame.Angles(0, 0, -math.pi * 0.5)`
       - Left wedge: `sliceCf * CFrame.new(-seg.halfChord * 0.5, 0, seg.apothem * 0.5) * CFrame.Angles(0, 0, math.pi * 0.5)`
   - **Base Layer**: `Color3.fromRGB(245, 158, 11)`, `Material = Enum.Material.Neon`, `Transparency = 0.74`, `y = floorY + 0.08`, full `spec.radius` / `spec.length`.
   - **Fill Layer**: `Material = Enum.Material.Neon`, `y = floorY + 0.14`. As `progress` moves `0 -> 1` in `Heartbeat`:
     - Color lerps from `Color3.fromRGB(245, 158, 11)` (amber) to `Color3.fromRGB(239, 68, 68)` (danger red); `Transparency` lerps from `0.54` down to `0.24`.
     - `Circle`: fill radius = `math.max(0.5, spec.radius * progress)`.
     - `Rect`: fill length = `math.max(0.5, spec.length * progress)` (grows forward from `(originX, originZ)` along `flat`).
     - `Cone`: fill radius = `math.max(0.5, spec.radius * progress)` using `computeConeFanSegments` with the same `halfAngleDeg` and segment count (reuse existing `WedgePart` instances in-place each frame — do **NOT** destroy/recreate parts every frame!).
   - **`BossHitStart` (`damageTelegraph`)**: Mark `telegraph.active = true`, snap fill progress to `1`, set `fillParts` color to `CRIMSON` and `Transparency = 0.12`. If a mid-telegraph part break reduced `spec.radius`, re-layout both `baseParts` and `fillParts` to the weakened spec.
   - **Cleanup**: `clearTelegraph(visual)` destroys `telegraph.container` so every base and fill part is cleaned up atomically.
2. **Physical Tail Sever (`DungeonRuntimeAdapter.luau`)**:
   - `computeSeveredTailImpulse`:
     - Guard all 5 inputs for finiteness; if `bossYaw` is non-finite use `0`.
     - Compute `dx = tailX - bossX`, `dz = tailZ - bossZ`, `len = math.sqrt(dx * dx + dz * dz)`.
     - If `len < 1e-4` (coincident), use boss backward direction `(+math.sin(bossYaw), +math.cos(bossYaw))` (recall boss forward is `(-sin(yaw), -cos(yaw))`).
     - Normalize `(dx, dz)` and return `dx * 12, 14, dz * 12`.
   - Debris clone safety:
     - Clone `entry.part` directly (works identically for `Boss_AshWyvern`'s `boss1_tail` `MeshPart` and whitebox `Part_Tail`).
     - Destroy all descendant `JointInstance` (`Motor6D`, `Weld`, `WeldConstraint`), `Script`/`LocalScript`, `BillboardGui`, and any child named `BreakFx`.
     - Clear attributes `BreakPartId`, `HitZone`, `HitZoneMult`, `PartBroken` to `nil` so client hit queries never treat severed debris as a boss hitbox.
     - Set `Anchored = false`, `CanCollide = true`, `CanQuery = false`, `CanTouch = false`, `Massless = false`, `DoubleSided = true` (if `MeshPart`), `CFrame = entry.part.CFrame`, `AssemblyLinearVelocity = Vector3.new(vx, vy, vz)`, `AssemblyAngularVelocity = Vector3.new(2.5, 4.0, -2.0)`.
     - Lifetime `12s` (fade over last `2s`, then `Destroy()`). Also destroy all debris on `BossRespawned`, `BossReset`, and `cleanup`.
3. **Boss Death Corpse Hold & Finish Slow-Motion**:
   - `computeCorpseFadeTransparency(elapsedDeadSec, holdSec, fadeSec, baseTransparency)`:
     - Clamp `base = math.clamp(baseTransparency or 0, 0, 1)` (if non-finite, `0`).
     - `hold = positiveOrZero(holdSec, 2.6)`, `fade = positiveOrZero(fadeSec, 0.9)`.
     - If `elapsedDeadSec` is non-finite or `<= hold`, return `base`.
     - If `fade <= 1e-6` or `elapsedDeadSec >= hold + fade`, return `1`.
     - Linear interpolation: `t = (elapsedDeadSec - hold) / fade` -> return `base + (1 - base) * t`.
   - Server (`DungeonRuntimeAdapter.luau`):
     - When `outcome.bossKilled == true`: set `visual.bossDiedAt = now`, `visual.deathSlowMoActive = true`, `clearTelegraph(visual)`, set `bossModel:SetAttribute("Alive", false)`, disable `nameGui`, set `CanQuery = false` on all `breakParts`, and call `AnimationDriver.setSpeed(model, 0.22)` right after `updateBossTargets` kicks off the `Dead` pose clip.
     - In `Heartbeat` (when `visual.bossDiedAt ~= nil`):
       - Once `now - visual.bossDiedAt >= 0.55` and `visual.deathSlowMoActive`, set `visual.deathSlowMoActive = false` and restore `AnimationDriver.setSpeed(model, 1.0)`.
       - Update `bodyParts` and non-severed `breakParts` transparency via `CombatFeelRules.computeCorpseFadeTransparency(now - visual.bossDiedAt, 2.6, 0.9, entry.baseTransparency)`.
       - Note: `presentBoss(visual, false)` must NOT snap `Transparency = 1` while `visual.bossDiedAt ~= nil` and `now - visual.bossDiedAt < 3.5` (let the corpse fade smoothly). Once `>= 3.5s` or if `bossDiedAt == nil`, keep `Transparency = 1`.
     - On `BossRespawned` / `BossReset`: set `visual.bossDiedAt = nil`, `visual.deathSlowMoActive = false`, restore `AnimationDriver.setSpeed(model, 1.0)`, restore `entry.part.CanQuery = entry.baseCanQuery`, reset `entry.wasBroken = false`, and clear `severedDebris`.
   - Client (`CombatController.client.luau`):
     - When `body.bossKilled == true` in `onCombatEvent`:
       - Compute `isNearbyWitness`: `isLocalAttacker` OR local character root is within `90` studs of `position`.
       - If `isNearbyWitness`, call `CombatFeelRules.getBossKillSlowMo(settings.reducedVfx)`:
         - Slow active weapon/character animation (`activeTrack:AdjustSpeed(slowMo.animTimeScale)` if playing) and set `hitstopUntil = math.max(hitstopUntil, os.clock() + slowMo.durationSec)` + `hitstopActive = true` (do NOT clamp `slowMo.durationSec` with `MAX_ZONE_HITSTOP_SEC`!).
         - Trigger `CameraShakeDriver.triggerPreset(slowMo.shakePreset)` and `CameraShakeDriver.triggerFovPunch(slowMo.shakePreset)`.
         - Play `SoundManager.playCue("BossPartBreak", { position = position, volumeMult = 1.15 })`.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `BossPoseRules.luau` exports `computeTelegraphFillProgress`, `computeConeFanSegments`, `shouldHideBrokenPartMesh`, and `computeSeveredTailImpulse` with `--!strict` and **zero** Roblox globals.
- [x] `CombatFeelRules.luau` exports `getBossKillSlowMo` and `computeCorpseFadeTransparency` with `--!strict` and **zero** Roblox globals.
- [x] `DungeonRuntimeAdapter.luau` renders 2-layer fill-up telegraphs (including paired `WedgePart` Cone fans updated in-place at 60Hz), physically severs the `Tail` mesh into colliding fading debris on break (restored on respawn), holds/fades the boss corpse over `2.6s + 0.9s` with initial `0.22x` death-clip slow-mo, and includes `bossKilled` in `broadcastBossHit`.
- [x] `CombatController.client.luau` triggers boss-kill finish slow-motion, shake, FOV punch, and SFX when `body.bossKilled == true` (with clean restoration after expiry/respawn/cleanup).
- [x] `tests/unit/BossPoseAndFeel.spec.luau` and `tests/unit/CombatFeelRules.spec.luau` cover all 6 new pure functions (happy paths, bounds, `reducedVfx`, zero/negative/`NaN`/`Inf` guards).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossPose` and `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter CombatFeel` both exit `0` (`stylua` + `selene` + content-check + `lune`).
- [x] No new failures introduced in `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` *(ignore the 3 pre-existing sheet-diff failures from modified `.xlsx`/`.txt` files)*.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-037.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (Excel/.txt sheets, Boss_AshWyvern.rbxmx, BossCombatFSM, DungeonRuntimeDomain, Hit Flash / slash VFX / new SFX keys).
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossPose` and `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter CombatFeel` until both exit 0, then report changed files and test summary concisely.
```
