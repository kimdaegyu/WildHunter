# TASK-038: Combat Juice Polish — Target Hit Flash, 3D Slash Arc VFX, Charge Stage Pulse & Pitch-Varied Swing/Charge Audio

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(all pure visual/audio spec formulas, Highlight budget caps, pooled arc/pulse geometry, and client wiring points are explicitly defined below — no architectural guesswork required)*
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: TODO
- **Pillar**: BossAction & HackAndSlash (Phase 4.6 Polish — Playtest Video Fixes #6 & #7)

## 1. Goal (1-2 sentences)
Deliver crisp Monster Hunter & hack-and-slash tactile feedback on every strike and charge by adding target model Hit Flash (`Highlight` blink on bosses and field mobs), 3D directional Slash Arc VFX per weapon/move, expanding Charge Stage 1/2/3 pulse VFX with rising-pitch resonant audio, and pitch-varied weapon swing whoosh SFX — all without altering Excel sheets or the 26-entry Zone 1 VFX manifest contract.

## 2. Scope & Files
### Modify — Pure Logic (`--!strict`, ZERO Roblox globals)
- `src/ReplicatedStorage/Shared/Rules/VfxContractRules.luau`
  - **Keep `defaultZone1VfxManifest()` strictly at its existing 26 entries** (existing unit tests assert exact count & order).
  - Add pure, deterministic helpers:
    - `VfxContractRules.resolveHitFlashSpec(isCritical: boolean?, isWeakPoint: boolean?, isPartBreak: boolean?, reducedVfx: boolean?): HitFlashSpec`
    - `VfxContractRules.resolveSlashArcSpec(weaponType: string?, moveSlot: string?, reducedVfx: boolean?): SlashArcSpec?`
    - `VfxContractRules.resolveChargePulseSpec(stage: number, reducedVfx: boolean?): ChargePulseSpec`
- `src/ReplicatedStorage/Shared/Rules/CombatFeelRules.luau`
  - Add pure, deterministic helpers:
    - `CombatFeelRules.getChargeStageFeedback(stage: number, reducedVfx: boolean?): ChargeStageFeedback`
    - `CombatFeelRules.getSwingAudioSpec(weaponType: string?, moveSlot: string?): SwingAudioSpec?`

### Modify — Client Systems & Controller
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/VfxManager.luau`
  - Add `VfxManager.flashModel(model: Model?, spec: VfxContractRules.HitFlashSpec)`
    - Applies a short client-local `Highlight` (`DepthMode = Enum.HighlightDepthMode.Occluded`, `OutlineTransparency = 0.2`) to a struck boss or field mob model and disables it automatically when `durationSec` elapses.
    - Reuses one `Highlight` per model, respects a strict concurrent cap `MAX_ACTIVE_FLASHES = 6` (evicting the oldest active flash so Roblox's 31-Highlight engine limit is never approached), disconnects on `model.Destroying`, and destroys all flash highlights in `VfxManager.cleanup()` and `VfxManager.refreshSettings()`.
  - Add `VfxManager.playSlashArc(originCf: CFrame, spec: VfxContractRules.SlashArcSpec)`
    - Spawns a lightweight 3D Neon crescent slash arc (6 thin angled segment parts forming a curved ribbon along `arcAngleDeg` at `radiusStuds`, tilted by `tiltDeg`, sweeping smoothly by `sweepDeg` while expanding slightly and fading `Transparency` to `1` over `durationSec`, then destroying/returning to folder).
    - Respects `currentBudget()` (`maxConcurrentBursts` throttling; non-essential low-tier slashes skip when `budget.allowNonEssential == false`, while `spec.essential == true` heavy/charge/special slashes still render cleanly with reduced duration).
  - Add `VfxManager.playChargePulse(origin: Vector3, spec: VfxContractRules.ChargePulseSpec)`
    - Reuses `VfxManager`'s existing `ringPool` and `emitterPool` to emit an expanding ground-to-torso charge ring (`ringDiameter`, stage color) plus upward burst sparks (`sparkCount`), respecting `currentBudget()` and cleaning up safely in `VfxManager.cleanup()`.
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
  - **Target Hit Flash**:
    - In `commitBossStrike` (0ms local prediction): flash the struck live boss via `VfxManager.flashModel(boss, VfxContractRules.resolveHitFlashSpec(false, effectiveWeak, false, settings.reducedVfx))`.
    - In `resolveNonBossTargets` (local mob cleave): flash every struck field mob within cleave range via `VfxManager.flashModel(mob, ...)`.
    - In `onHitBroadcast` (server-confirmed hits, especially `isPartBreak`, `isCrit`, `isWeakPoint`, or remote co-op hits): if a live boss is near `(x, y, z)` (within `26` studs), flash it with `VfxContractRules.resolveHitFlashSpec(isCrit, body.isWeakPoint == true, isPartBreak, settings.reducedVfx)` (when not already covered by an ordinary normal predicted hit, or always on `isPartBreak` / `isCrit` / `isWeakPoint`).
  - **3D Slash Arc + Swing Audio**:
    - In `onHitStart(slot)` (on the first hit tick of each attack serial, so multi-tick moves don't spam arcs/whooshes):
      - Build facing `originCf = CFrame.lookAt(root.Position + Vector3.new(0, 0.35, 0), root.Position + Vector3.new(facing.x, 0.35, facing.z))` and call `VfxManager.playSlashArc(originCf, slashSpec)` when `resolveSlashArcSpec` returns non-nil.
      - Call `CombatFeelRules.getSwingAudioSpec(weaponType, slot)`; when non-nil, play `SoundManager.playCue(swing.cueId, { volumeMult = swing.volumeMult, playbackSpeed = swing.playbackSpeed })`.
  - **Charge Stage 1/2/3 VFX + Rising Audio**:
    - Replace the flat `UiClick` sound on `ChargeFlash:<stage>` (and `ChargeFlash` animation marker + `ChargeOvercharged`) with a shared helper `triggerChargeStageFeedback(stage: number, isOvercharged: boolean)`:
      - Resolves `CombatFeelRules.getChargeStageFeedback(stage, settings.reducedVfx)` and `VfxContractRules.resolveChargePulseSpec(stage, settings.reducedVfx)`.
      - Calls `flashCharge(stageColor)` + `VfxManager.playChargePulse(root.Position, pulseSpec)` (when character root exists).
      - Plays rising-pitch `SoundManager.playCue("Evade", { volumeMult = fb.volumeMult, playbackSpeed = fb.pitchScale })`, and on `stage >= 3` (not overcharged) layers `SoundManager.playCue("HitHeavy", { volumeMult = 0.42, playbackSpeed = 1.35 })` for a deep full-charge lock-in thump.
      - Triggers `CameraShakeDriver.triggerPreset(fb.shakePreset)` when `fb.shakePreset ~= "None"`, and `CameraShakeDriver.triggerFovPunch("Light")` on `stage >= 3`.

### Modify — Tests
- `tests/unit/VfxContractRules.spec.luau`
  - Add pure Lune unit tests for `resolveHitFlashSpec`, `resolveSlashArcSpec`, and `resolveChargePulseSpec` (and confirm `defaultZone1VfxManifest()` stays untouched at 26 entries).
- `tests/unit/CombatFeelRules.spec.luau`
  - Add pure Lune unit tests for `getChargeStageFeedback` and `getSwingAudioSpec`.

### Out of Scope (Do NOT touch)
- Any Excel sheets or `.txt` files (`SoundDataSheet.xlsx/.txt`, `MonsterDataSheet.xlsx/.txt`, `WeaponMoveDataSheet.xlsx/.txt`, etc.).
- `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau` and `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`.
- `src/ServerStorage/Prefabs/Boss_AshWyvern.rbxmx`.
- `VfxContractRules.defaultZone1VfxManifest()` 26-entry list.

## 3. Reference (Optional — KDS Reuse)
- From `docs/kds-index.md`: `src\ReplicatedStorage\Shared\Util\UnitFlashVFX.luau` (concept reference only for pooled Highlight hit-flash lifetime — implement directly inside WildHunter's `VfxContractRules` + `VfxManager` without importing KDS dependencies).

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Rules/VfxContractRules.luau`
```luau
export type RgbColor = {
	r: number, -- 0..255
	g: number, -- 0..255
	b: number, -- 0..255
}

export type HitFlashSpec = {
	tier: "Normal" | "Crit" | "WeakPoint" | "PartBreak",
	color: RgbColor,
	fillTransparency: number, -- [0, 1]
	durationSec: number, -- > 0
}

export type SlashArcSpec = {
	radiusStuds: number,
	arcAngleDeg: number, -- total angular span of the arc ribbon
	tiltDeg: number, -- roll tilt around forward axis (-50..50 or 85 for vertical slam)
	sweepDeg: number, -- signed yaw rotation swept during playback
	durationSec: number,
	thicknessStuds: number,
	color: RgbColor,
	essential: boolean, -- true for Charge2/Charge3/Special so Reduced VFX still shows big finishers
}

export type ChargePulseSpec = {
	stage: number, -- clamped integer 1..3
	color: RgbColor,
	ringDiameter: number,
	sparkCount: number,
	durationSec: number,
	essential: boolean,
}

-- Priority: PartBreak > WeakPoint > Crit > Normal.
-- Normal: white (255,255,255), fillTransparency 0.42, duration 0.08s
-- Crit: gold (255,214,88), fillTransparency 0.30, duration 0.11s
-- WeakPoint: amber-orange (255,150,70), fillTransparency 0.28, duration 0.12s
-- PartBreak: intense amber-white (255,190,80), fillTransparency 0.16, duration 0.18s
-- When reducedVfx == true: durationSec *= 0.55 and fillTransparency = math.min(0.85, fillTransparency + 0.25).
function VfxContractRules.resolveHitFlashSpec(
	isCritical: boolean?,
	isWeakPoint: boolean?,
	isPartBreak: boolean?,
	reducedVfx: boolean?
): HitFlashSpec

-- Returns 3D slash arc parameters for melee/magic attack slots, or nil for non-slash moves (e.g. "Tackle", "Dodge", "").
-- Supports moveSlots: "Normal1", "Normal2", "Normal3", "Charge1", "Charge2", "Charge3", "Special".
-- Weapon scaling: Greatsword (1.0x radius, wide heavy arcs), Hammer (0.95x radius, vertical/heavy tilt),
-- DualBlades (0.72x radius, fast crisp 0.14s arcs), Staff (0.85x radius, violet arcane arcs). Unknown weapon falls back to Greatsword.
-- Color progression: Normal1..3 -> weapon base color; Charge1 -> gold (250,204,21); Charge2 -> amber (245,158,11);
-- Charge3 / Special -> crimson-orange (239,68,68) with essential = true.
-- When reducedVfx == true: durationSec *= 0.8 and arcAngleDeg *= 0.85.
function VfxContractRules.resolveSlashArcSpec(
	weaponType: string?,
	moveSlot: string?,
	reducedVfx: boolean?
): SlashArcSpec?

-- Stage clamped to integer [1, 3] (non-finite or <= 1 -> 1; >= 3 -> 3).
-- Stage 1: gold (250,204,21), ringDiameter 5.5, sparkCount 8, duration 0.28s, essential = false
-- Stage 2: amber (245,158,11), ringDiameter 7.5, sparkCount 14, duration 0.34s, essential = true
-- Stage 3: crimson (239,68,68), ringDiameter 10.0, sparkCount 22, duration 0.42s, essential = true
-- When reducedVfx == true: sparkCount = math.max(4, math.floor(sparkCount * 0.45)), durationSec *= 0.75.
function VfxContractRules.resolveChargePulseSpec(stage: number, reducedVfx: boolean?): ChargePulseSpec
```

### 4.2 `src/ReplicatedStorage/Shared/Rules/CombatFeelRules.luau`
```luau
export type ChargeStageFeedback = {
	stage: number, -- clamped integer 1..3
	pitchScale: number, -- rising pitch across stages (0.92 -> 1.12 -> 1.35)
	volumeMult: number, -- (0.65 -> 0.85 -> 1.05)
	shakePreset: CameraShakePreset, -- None -> Light -> Medium (downgraded under reducedVfx)
	fovPunchPreset: CameraShakePreset, -- None -> None -> Light (None under reducedVfx)
	layerHeavyThump: boolean, -- true only on stage == 3
}

export type SwingAudioSpec = {
	cueId: SfxCueId, -- "Dodge" (reuses existing Whoosh By Fast Airy row without editing SoundDataSheet)
	playbackSpeed: number, -- pitch-shifted per weapon & move weight
	volumeMult: number,
}

-- Clamps stage to integer [1, 3] (non-finite -> 1).
-- Normal:
--   1: pitchScale 0.92, volumeMult 0.65, shakePreset "None",   fovPunchPreset "None",  layerHeavyThump false
--   2: pitchScale 1.12, volumeMult 0.85, shakePreset "Light",  fovPunchPreset "None",  layerHeavyThump false
--   3: pitchScale 1.35, volumeMult 1.05, shakePreset "Medium", fovPunchPreset "Light", layerHeavyThump true
-- When reducedVfx == true: stage 2 shakePreset -> "None", stage 3 shakePreset -> "Light", fovPunchPreset -> "None".
function CombatFeelRules.getChargeStageFeedback(stage: number, reducedVfx: boolean?): ChargeStageFeedback

-- Returns pitch-shifted whoosh audio parameters for attack moveSlots, or nil for unknown/non-attack slots.
-- Supports: "Normal1", "Normal2", "Normal3", "Charge1", "Charge2", "Charge3", "Special", "Tackle".
-- Base playbackSpeed by weaponType (unknown -> Greatsword):
--   Greatsword: 0.72, Hammer: 0.65, DualBlades: 1.28, Staff: 1.05.
-- Move modifiers:
--   Normal1/2: 1.0x speed, volume 0.45
--   Normal3:   0.92x speed, volume 0.55
--   Charge1:   0.88x speed, volume 0.60
--   Charge2:   0.82x speed, volume 0.70
--   Charge3 / Special: 0.74x speed, volume 0.82
--   Tackle:    0.78x speed, volume 0.55
-- Final playbackSpeed clamped to [0.5, 1.6]; volumeMult clamped to [0.2, 1.0].
function CombatFeelRules.getSwingAudioSpec(weaponType: string?, moveSlot: string?): SwingAudioSpec?
```

### 4.3 Exact Adapter Rules & Edge Cases
1. **Hit Flash (`VfxManager.flashModel`)**:
   - Validate `model ~= nil and typeof(model) == "Instance" and model:IsA("Model") and model.Parent ~= nil`.
   - Maintain a per-model `FlashState` table (`highlight: Highlight`, `token: number`, `startedAt: number`, `destroying: RBXScriptConnection?`).
   - Increment `token` on repeated flashes on the same model so a previous `task.delay` never turns off a newer flash early!
   - Enforce `MAX_ACTIVE_FLASHES = 6`: before activating a new model's flash when `activeFlashCount >= 6`, disable the oldest active flash first so Roblox's 31-Highlight cap is never hit in 4-player mob swarms.
   - `highlight.Adornee = model`, `highlight.FillColor = Color3.fromRGB(spec.color.r, spec.color.g, spec.color.b)`, `highlight.FillTransparency = spec.fillTransparency`, `highlight.OutlineColor = highlight.FillColor`, `highlight.OutlineTransparency = math.min(1, spec.fillTransparency + 0.25)`, `highlight.DepthMode = Enum.HighlightDepthMode.Occluded`, `highlight.Enabled = true`, `highlight.Parent = getRuntimeFolder()`.
   - Note: placing the `Highlight` under `getRuntimeFolder()` with `Adornee = model` keeps server-owned boss/mob models clean and guarantees `VfxManager.cleanup()` destroys every client flash highlight cleanly.
2. **3D Slash Arc (`VfxManager.playSlashArc`)**:
   - Validate `finiteVector(originCf.Position)` and `spec ~= nil`.
   - Check `budget = currentBudget()`: if `not spec.essential and not budget.allowNonEssential`, return immediately; if `activeCount >= budget.maxConcurrentBursts`, return immediately.
   - Build a temporary `Folder` under `getRuntimeFolder()` containing `ARC_SEGMENTS = 6` thin Neon `Part`s (`Anchored = true`, `CanCollide = false`, `CanQuery = false`, `CanTouch = false`, `CastShadow = false`) arranged along the circular arc of radius `spec.radiusStuds` spanning `[-halfArc, +halfArc]` in the plane tilted by `spec.tiltDeg`.
   - Animate smoothly over `spec.durationSec` via a single lightweight `RunService.RenderStepped` (or `Heartbeat`) loop (or per-burst tween/step) that rotates the arc through `spec.sweepDeg`, expands radius slightly (`1.0 -> 1.15x`), and fades `Transparency` from `0.15` to `1.0`, then destroys the folder and decrements `activeCount` cleanly (also registered in `activeBursts` so `VfxManager.cleanup()` tears it down immediately with zero leaks).
3. **Charge Stage Pulse (`VfxManager.playChargePulse`)**:
   - Validate `finiteVector(origin)` and `spec ~= nil`.
   - Check `budget = currentBudget()`: if `not spec.essential and not budget.allowNonEssential`, return immediately; respect `budget.maxConcurrentBursts`.
   - Reuse existing `ringPool` + `emitterPool` (same pattern as `playWhiteboxBurst`) with `Color3.fromRGB(spec.color.r, spec.color.g, spec.color.b)`, `ringDiameter = spec.ringDiameter`, `count = spec.sparkCount`, `upward = true`, `durationSec = spec.durationSec`.
4. **CombatController Deduplication & Safety**:
   - In `onHitStart(slot)`, track `lastSwingVisualSerial` so multi-tick attacks (`hitIndex == 2+`) trigger the slash arc and swing audio **once per swing** (at `hitIndex == 1`), not repeatedly on every tick.
   - Do not trigger slash arc or swing audio while `isCarryingCage()` is true.
   - In `onHitBroadcast`, only flash a nearby live boss if `(bossRoot.Position - position).Magnitude <= 26`; skip redundant normal-hit flash for `isLocalAttacker` when `alreadyPredicted == true` and `not isPartBreak and not isCrit and not body.isWeakPoint`.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `VfxContractRules.luau` exports `resolveHitFlashSpec`, `resolveSlashArcSpec`, and `resolveChargePulseSpec` with `--!strict`, **zero** Roblox globals, and leaves `defaultZone1VfxManifest()` at its exact 26 entries.
- [ ] `CombatFeelRules.luau` exports `getChargeStageFeedback` and `getSwingAudioSpec` with `--!strict` and **zero** Roblox globals.
- [ ] `VfxManager.luau` implements `flashModel` (pooled per-model `Highlight`, cap 6, token-guarded disable, clean teardown), `playSlashArc` (3D Neon arc sweep, budget-aware, clean teardown), and `playChargePulse` (pooled ring + sparks).
- [ ] `CombatController.client.luau` wires boss/mob Hit Flash, once-per-swing Slash Arc + pitch-varied Swing Audio, and Charge Stage 1/2/3 pulse VFX + rising-pitch audio + stage shake/FOV punch.
- [ ] `tests/unit/VfxContractRules.spec.luau` and `tests/unit/CombatFeelRules.spec.luau` test all 5 new pure functions (happy paths, priority ordering, weapon/move variants, `reducedVfx`, `nil`/unknown/`NaN`/Inf guards).
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter VfxContract` and `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter CombatFeel` both exit `0` (`stylua` + `selene` + content-check + `lune`).
- [ ] No new failures introduced in `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` *(ignore the 3 pre-existing sheet-diff failures from modified `.xlsx`/`.txt` files)*.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-038.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (Excel/.txt sheets, BossPoseRules, DungeonRuntimeAdapter, Boss_AshWyvern.rbxmx, or the 26-entry defaultZone1VfxManifest list).
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter VfxContract` and `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter CombatFeel` until both exit 0, then report changed files and test summary concisely.
```
