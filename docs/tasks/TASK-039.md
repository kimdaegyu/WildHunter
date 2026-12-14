# TASK-039: Audio Playback Fix (SFX/BGM Silence Bug) & High-Quality Procedural Combat VFX

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(exact root-cause audio fixes, updated pure Luau specs, and procedural Beam/Particle VFX formulas are fully specified below — no architectural guesswork required)*
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE
- **Pillar**: BossAction & HackAndSlash (Phase 4.6 Polish — Playtest Video Fixes #1 & #2)

## 1. Goal (1-2 sentences)
Fix the critical audio silence bug that blocked 100% of SFX on first playback (and harden BGM/SFX `SoundGroup` hierarchy under `SoundService`), wire the newly synced `SwingLight`/`SwingHeavy`/`ChargeTick` rows in `SoundDataSheet.txt`, and upgrade the Greatsword/melee Slash Arc, Hit Impact, Weapon Trail, and Hit Flash VFX from flat low-quality whitebox blocks into crisp multi-layered curved Beam crescents, directional sparks, and shockwaves.

## 2. Scope & Files
### Modify — Pure Logic (`--!strict`, ZERO Roblox globals)
- `src/ReplicatedStorage/Shared/Util/SoundVoiceBudget.luau`
  - Fix `SoundVoiceBudget.allowCooldown(lastPlayClock: number?, now: number, cooldown: number): boolean` so `lastPlayClock == nil` (never played yet) returns `true` (provided `now` and `cooldown` are finite), while keeping existing non-finite (`NaN`, `math.huge`, `-math.huge`) rejection intact.
- `src/ReplicatedStorage/Shared/Rules/CombatFeelRules.luau`
  - Extend `SfxCueId` union with `"SwingLight" | "SwingHeavy" | "ChargeTick"`.
  - Add `"SwingLight"`, `"SwingHeavy"`, `"ChargeTick"` entries to `SFX_POLICIES`.
  - Update `CombatFeelRules.getSwingAudioSpec(weaponType: string?, moveSlot: string?): SwingAudioSpec?` to return `"SwingHeavy"` for heavy weapons/finishers and `"SwingLight"` for fast/light swings (exact mapping in Section 4.2).
- `src/ReplicatedStorage/Shared/Rules/VfxContractRules.luau`
  - **Keep `defaultZone1VfxManifest()` strictly at its existing 26 entries.**
  - Extend `SlashArcSpec` with high-quality rendering parameters (`ribbonWidthStuds`, `coreColor`, `sparkCount`, `hasShockwave`) while preserving all existing fields.
  - Refine `resolveHitFlashSpec` `fillTransparency` values so giant bosses get a crisp rim+flash rather than an opaque solid block (`Normal: 0.56`, `Crit: 0.44`, `WeakPoint: 0.40`, `PartBreak: 0.24`; `reducedVfx` still adds `+0.25` capped at `0.85`).

### Modify — Client Systems & Controller
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/SoundManager.luau`
  - **Fix critical silence bug (line 303)**: pass `lastPlayedAt[row.Id]` (`number?`) directly to `SoundVoiceBudget.allowCooldown(...)` instead of `lastPlayedAt[row.Id] or -math.huge`.
  - **Fix `SoundGroup` parenting (`ensureGroups`)**: create the `Master` `SoundGroup` directly under `SoundService` (`SoundService.WildHunterMaster`), with `BGM`, `UI`, `Combat`, `System` `SoundGroup`s parented directly under `Master` (matches proven `KDefenceSimulator` pattern — never wrap `Master` inside a `Folder`).
  - **Studio load diagnostics**: when `RunService:IsStudio()` is true, spawn a non-blocking 3s check on newly created `Sound`s; if `sound.Parent ~= nil and not sound.IsLoaded and sound.TimeLength <= 0`, warn once per `AssetId` (`warn("[SoundManager] Audio failed to load:", playable.SoundKey, playable.AssetId)`) so broken/private IDs are immediately visible in Output.
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/VfxManager.luau`
  - **Upgrade `playSlashArc`**: replace the broken 6-stick radial `Part` loop (where `Size.X` and `Size.Z` were swapped 90° and rendered thin spokes) with a **multi-layered curved `Beam` crescent slash**:
    - 2 layered curved `Beam`s per arc (`CoreBeam` = pure white hot edge, `AuraBeam` = wider weapon/charge energy ribbon) across 4 curved `Attachment` segments (3 chained curved `Beam` pairs or 2-segment curved `Beam` arc with `CurveSize0`/`CurveSize1`, `FaceCamera = false` lying in the slash plane, `LightEmission = 1`, `LightInfluence = 0`, tapered `Width0`/`Width1` and `Transparency` `NumberSequence` fading sharply to `1` at both ends).
    - **Ease-out sweep curve**: `eased = 1 - (1 - progress)^3` so the blade slashes violently forward in the first 35% and leaves a thinning glowing afterimage over the remaining 65%.
    - **Tip spark burst**: emit `spec.sparkCount` stretched sparks (`Squash` / directional burst) along the arc tangent when `spec.sparkCount > 0`.
    - **Heavy shockwave**: when `spec.hasShockwave == true` (`Charge2`, `Charge3`, `Special`), also trigger a pooled expanding ground/impact shockwave ring + upward ember burst.
  - **Upgrade melee hit whitebox bursts (`VFX_Hit_Normal`, `VFX_Hit_Crit`, `VFX_Hit_WeakPoint`, `VFX_Boss_PartBreak`)**:
    - In addition to directional elongated sparks (`emitter.Squash = NumberSequence.new(0.8)` or `Speed`/`Size` taper), spawn a brief **X-cross neon slash flash** (2 thin crossed Neon slash strips rotating/stretching and fading over `0.14s–0.22s`) so every Greatsword hit pops visibly against dark boss silhouettes.
  - **Upgrade fallback Weapon Trail (`buildTrail`)**:
    - 3-stop `ColorSequence` (pure white leading edge → weapon accent color → deep saturated tail), `WidthScale` tapering `1.0 -> 0.0`, `LightEmission = 0.85`, `FaceCamera = false`, `TextureMode = Enum.TextureMode.Stretch`.
  - **Refine `flashModel` outline**: `OutlineTransparency = math.min(0.6, spec.fillTransparency * 0.25)` so the rim pops crisply even with subtler `FillTransparency`.
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
  - In `Present.triggerChargeStageFeedback`: play `"ChargeTick"` instead of `"Evade"` (with automatic fallback to `"Evade"` if `SoundManager.playCue("ChargeTick", ...)` returns `false`).
  - Keep `playSwingVisuals` calling `CombatFeelRules.getSwingAudioSpec(weaponType, slot)` and `VfxManager.playSlashArc(...)` once per attack serial.

### Modify — Tests
- `tests/unit/SoundVoiceBudget.spec.luau`: add assertions for `allowCooldown(nil, 10, 0.1) == true`, `allowCooldown(nil, 0/0, 0.1) == false`, `allowCooldown(nil, 10, math.huge) == false`, and `allowCooldown(-math.huge, 10, 0.1) == false`.
- `tests/unit/SoundTableLoader.spec.luau`: verify `"SwingLight"`, `"SwingHeavy"`, and `"ChargeTick"` resolve from the synced `SoundDataSheet.txt`.
- `tests/unit/CombatFeelRules.spec.luau`: update `getSwingAudioSpec` assertions for `"SwingHeavy"` vs `"SwingLight"` and verify `getSfxPolicy` for the 3 new cues.
- `tests/unit/VfxContractRules.spec.luau`: update `resolveHitFlashSpec` `fillTransparency` expectations and test the new `SlashArcSpec` fields (`ribbonWidthStuds`, `coreColor`, `sparkCount`, `hasShockwave`).

### Out of Scope (Do NOT touch)
- Any `.xlsx` or `.txt` files (`SoundDataSheet.xlsx/.txt` was already updated & synced).
- `BossPoseRules.luau`, `DungeonRuntimeAdapter.luau`, `Boss_AshWyvern.rbxmx`, or `applyBossSoftBody` / `updateBossCameraFade` in `CombatController.client.luau` (handled separately in `TASK-040`).
- `VfxContractRules.defaultZone1VfxManifest()` 26-entry list.

## 3. Reference (Optional — KDS Reuse)
- From `docs/kds-index.md`: `src\ReplicatedStorage\Controllers\SoundManager.luau` (line 292 pattern: parent `Master` `SoundGroup` directly to `SoundService`, then `BGM`/`UI`/`System`/`Combat` under `Master`).

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Util/SoundVoiceBudget.luau`
```luau
-- Returns true immediately when cooldown <= 0.
-- When lastPlayClock == nil (first play), returns true if now and cooldown are finite.
-- Rejects non-finite lastPlayClock (NaN, +inf, -inf), now, or cooldown when cooldown > 0.
function SoundVoiceBudget.allowCooldown(lastPlayClock: number?, now: number, cooldown: number): boolean
	if type(cooldown) == "number" and cooldown <= 0 then
		return true
	end
	if not isFinite(now) or not isFinite(cooldown) then
		return false
	end
	if lastPlayClock == nil then
		return true
	end
	if not isFinite(lastPlayClock) then
		return false
	end
	return now - lastPlayClock >= cooldown
end
```

### 4.2 `src/ReplicatedStorage/Shared/Rules/CombatFeelRules.luau`
```luau
export type SfxCueId =
	"HitLight"
	| "HitHeavy"
	| "HitCrit"
	| "Dodge"
	| "Evade"
	| "BossTelegraph"
	| "BossPartBreak"
	| "BossStun"
	| "CageOpen"
	| "UiClick"
	| "SwingLight"
	| "SwingHeavy"
	| "ChargeTick"
```
- `SFX_POLICIES` additions:
  - `SwingLight = { cueId = "SwingLight", rowId = 27, priority = 26, cooldownSec = 0.08, volumeScale = 0.72 }`
  - `SwingHeavy = { cueId = "SwingHeavy", rowId = 28, priority = 36, cooldownSec = 0.10, volumeScale = 0.85 }`
  - `ChargeTick = { cueId = "ChargeTick", rowId = 29, priority = 52, cooldownSec = 0.08, volumeScale = 0.78 }`
- `getSwingAudioSpec(weaponType, moveSlot)`:
  - Cue selection:
    - `"SwingHeavy"` when `weapon` is `"Greatsword"` or `"Hammer"`, OR when `moveSlot` is `"Normal3"`, `"Charge2"`, `"Charge3"`, `"Special"`, or `"Tackle"`.
    - `"SwingLight"` otherwise (`DualBlades`/`Staff` on `"Normal1"`, `"Normal2"`, `"Charge1"`).
  - Keep existing `playbackSpeed` (`baseSpeed * speedMult`, clamped `[0.5, 1.6]`) and `volumeMult` (`[0.2, 1.0]`, boosted slightly for clarity: `Normal1/2 = 0.65`, `Normal3 = 0.75`, `Charge1 = 0.80`, `Charge2 = 0.88`, `Charge3/Special = 1.0`, `Tackle = 0.70`).

### 4.3 `src/ReplicatedStorage/Shared/Rules/VfxContractRules.luau`
```luau
export type SlashArcSpec = {
	radiusStuds: number,
	arcAngleDeg: number,
	tiltDeg: number,
	sweepDeg: number,
	durationSec: number,
	thicknessStuds: number,
	ribbonWidthStuds: number, -- radial blade width of the crescent ribbon (e.g. 2.2..4.2 studs)
	color: RgbColor,
	coreColor: RgbColor, -- hot white/tinted inner edge ({ r = 255, g = 255, b = 255 } or warm white)
	sparkCount: number, -- swept spark burst count (0..18, scaled down under reducedVfx)
	hasShockwave: boolean, -- true for Charge2, Charge3, Special (false under reducedVfx except Charge3/Special)
	essential: boolean,
}
```
- `resolveSlashArcSpec` new field values (Greatsword baseline; scale `ribbonWidthStuds` by `WEAPON_RADIUS_SCALE[weapon]`):
  - `Normal1`: `ribbonWidthStuds = 2.4`, `sparkCount = 6`, `hasShockwave = false`
  - `Normal2`: `ribbonWidthStuds = 2.6`, `sparkCount = 7`, `hasShockwave = false`
  - `Normal3`: `ribbonWidthStuds = 3.1`, `sparkCount = 10`, `hasShockwave = false`
  - `Charge1`: `ribbonWidthStuds = 3.4`, `sparkCount = 12`, `hasShockwave = false`
  - `Charge2`: `ribbonWidthStuds = 3.8`, `sparkCount = 15`, `hasShockwave = true`
  - `Charge3`: `ribbonWidthStuds = 4.4`, `sparkCount = 18`, `hasShockwave = true`
  - `Special`: `ribbonWidthStuds = 4.2`, `sparkCount = 18`, `hasShockwave = true`
  - `coreColor`: `{ r = 255, g = 255, b = 255 }` for `Normal1..3`, `{ r = 255, g = 250, b = 220 }` for `Charge1..2`, `{ r = 255, g = 235, b = 200 }` for `Charge3`/`Special`.
  - When `reducedVfx == true`: `sparkCount = math.floor(sparkCount * 0.4)`, `ribbonWidthStuds *= 0.85`, and `hasShockwave = (moveSlot == "Charge3" or moveSlot == "Special")`.
- `resolveHitFlashSpec` refined `fillTransparency`:
  - `Normal`: `0.56` (duration `0.08s`)
  - `Crit`: `0.44` (duration `0.11s`)
  - `WeakPoint`: `0.40` (duration `0.12s`)
  - `PartBreak`: `0.24` (duration `0.18s`)
  - When `reducedVfx == true`: `durationSec *= 0.55`, `fillTransparency = math.min(0.85, fillTransparency + 0.25)`.

### 4.4 `VfxManager.playSlashArc` Geometry Rules (No 90° Rotation Bug!)
1. Create a single inert carrier `Part` (`Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Transparency = 1, Size = Vector3.new(0.2, 0.2, 0.2)`) pivoted at `arcCf = originCf * CFrame.Angles(0, sweepRad, 0) * CFrame.Angles(0, 0, tiltRad)`.
2. Place `N = 5` `Attachment` points along the circular arc at angles `a_i` from `-halfArc` to `+halfArc` on the XZ plane of the carrier (`pos = Vector3.new(math.sin(a) * r, 0, -math.cos(a) * r)`). Orient each Attachment's `Axis` **radially outward** (so a `Beam` with `FaceCamera = false` lies flat in the slash plane as a wide crescent blade ribbon, NOT edge-on!).
3. For each consecutive pair `(Att[i], Att[i+1])`, build 2 `Beam`s:
   - **`AuraBeam`** (outer colored energy ribbon): `Width0` / `Width1` tapered by `math.sin(t * math.pi)` profile (`0.15` at tips → `spec.ribbonWidthStuds` at center), `Color = ColorSequence.new(spec.color)`, `LightEmission = 0.9`, `LightInfluence = 0`, `Segments = 8`, `FaceCamera = false`, `CurveSize0`/`CurveSize1` computed to match the circular arc tangent (`chord * 0.22`).
   - **`CoreBeam`** (bright inner blade edge): `Width0` / `Width1` = `0.38 * AuraWidth`, `Color = ColorSequence.new(spec.coreColor)`, `LightEmission = 1.0`, `LightInfluence = 0`, `Segments = 8`, `FaceCamera = false`.
4. Animate over `durationSec` using ease-out `eased = 1 - (1 - progress) ^ 3`:
   - Rotate carrier CFrame from `sweepStart = -sweepRad * 0.45` to `sweepEnd = sweepRad * 0.55` via `eased`.
   - Expand radius from `0.88x` to `1.14x` via `eased`.
   - Thin widths from `1.0x` to `0.25x` and ramp `Transparency` from `0.05` (core) / `0.18` (aura) to `1.0` smoothly over the second half of `progress`.
5. Emit swept sparks at the arc midpoint/leading edge using `emitterPool` (when `spec.sparkCount > 0` and scaled by `budget.burstScale`), and if `spec.hasShockwave` is true, trigger a pooled expanding ring at `originCf * CFrame.new(0, -1.0, -spec.radiusStuds * 0.45)`.
6. Register in `activeBursts` so `VfxManager.cleanup()` disconnects `Heartbeat` and destroys the carrier cleanly with zero leaks.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `SoundVoiceBudget.allowCooldown(nil, now, cooldown)` returns `true` for finite `now`/`cooldown`, fixing the first-play SFX silence bug while keeping non-finite guards passing.
- [ ] `SoundManager.luau` passes `lastPlayedAt[row.Id]` (without `or -math.huge`) and parents `WildHunterMaster` `SoundGroup` directly to `SoundService`.
- [ ] `CombatFeelRules.luau` exports updated `SfxCueId` and `getSwingAudioSpec` using `"SwingHeavy"` / `"SwingLight"` and `SFX_POLICIES` includes `"SwingLight"`, `"SwingHeavy"`, `"ChargeTick"`.
- [ ] `VfxContractRules.luau` exports extended `SlashArcSpec` and refined `resolveHitFlashSpec` with zero Roblox globals and exact 26-entry `defaultZone1VfxManifest()`.
- [ ] `VfxManager.luau` renders multi-layer curved `Beam` crescent slash arcs, X-cross hit impact flashes + elongated sparks, and 3-stop tapered weapon trails cleanly with full `cleanup()` teardown.
- [ ] Targeted verifies all exit `0`:
  - `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Sound`
  - `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter VfxContract`
  - `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter CombatFeel`

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-039.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (Excel/.txt files, BossPoseRules, DungeonRuntimeAdapter, Boss_AshWyvern.rbxmx, or the 26-entry defaultZone1VfxManifest list).
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Sound`, `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter VfxContract`, and `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter CombatFeel` until all exit 0, then report changed files and test summary concisely.
```
