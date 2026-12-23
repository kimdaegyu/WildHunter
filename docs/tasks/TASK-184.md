# TASK-184: Boss Gimmick Melee Rules, Clone Ready-Pose Math & Package B (Aion2-Style VFX/Telegraph Clarity)

- **Owner**: Cursor (`Grok 4.7 High`) / Antigravity (Spec & Review)
- **Recommended Model**: Cursor **`Grok 4.7 High`** *(pure-Luau rules + well-scoped client VFX/telegraph visual upgrades + deterministic Lune unit tests)*
- **Fallback Escalation**: Escalate to **Antigravity (`Gemini Neon`)** directly if `Grok 4.7 High` fails verification after 1 retry.
- **Depends On**: `TASK-183` (`DONE`)
- **Status**: DONE (`verify.ps1` exit 0; 1004/1004 tests, 108 files)
- **Pillar**: BossAction

## 1. Goal
Prepare the pure-Luau rules needed for melee-only boss gimmick destruction and clone pre-dash stance, and deliver **Package B (Aion2-Style Telegraph & VFX Clarity)** on the client with zero server changes:
1. Extend `BossGimmickRules.luau` with three pure deterministic helpers (`resolveSpearHitWeight`, `isTargetInAttackArc`, `computeCloneReadyPose`) + complete unit tests in `tests/unit/BossGimmickRules.spec.luau`.
2. Upgrade `BossTelegraphController.luau` for crisp visibility on bright biomes (Snow B13–B15 / Sand B7–B9): darker contrast backing, `-0.20s` peak rim thickness pulse (`1.6x`), and **pooled detonation burst parts** (eliminating per-burst `Instance.new`/`Destroy` frame hitches).
3. Upgrade `VfxManager.luau` with dual-layer `Beam` visuals for boss lasers (`VFX_Boss_BeamStream`, `VFX_Boss_ClimaxBeam`), multi-blade crescent arc slash flashes for `VFX_Boss_CloneStrike`, and a crisp `VFX_Boss_GimmickHit` spark+ring preset ready for `TASK-185`.

## 2. Scope & Files
### Create / Modify
- **Modify** `src/ReplicatedStorage/Shared/Rules/BossGimmickRules.luau`
- **Modify** `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau`
- **Modify** `src/StarterPlayer/StarterPlayerScripts/Client/Systems/VfxManager.luau`
- **Modify** `tests/unit/BossGimmickRules.spec.luau`

### Out of Scope (Do NOT touch)
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` and `CombatRuntimeAdapter.luau` — handled in `TASK-185` (melee-only gimmick authority, `ProximityPrompt` removal, Package A 60 FPS server→client motion migration, and clone `Trail` + ready-pose wiring).
- `src/ReplicatedStorage/Shared/Rules/VfxContractRules.luau` — do NOT alter existing manifest counts (Zone 1: 28, Phase 2: 6, Phase 3: 3, Phase 4A: 4, Phase 4B: 3, Phase 4C: 4, Phase 4D: 4, Phase 5: 4).
- `BossMultiStageRules.luau`, `BossHazardRules.luau`, `BossPatternStageRules.luau`, `DungeonRuntimeDomain.luau`, Excel/CSV tables, or `docs/HANDOFF.md`.

## 3. Specification & Data Contracts

> **Pure Luau Rule**: `BossGimmickRules.luau` MUST remain `--!strict`, 100% pure Luau (zero Roblox engine globals, deterministic, immutable).

---

### 3.1 `BossGimmickRules.luau` Extensions
Add exported constants (keep all prior Phase 4A–5 constants intact):
```luau
BossGimmickRules.MELEE_GIMMICK_HALF_ANGLE_DEG = 80.0
BossGimmickRules.MELEE_GIMMICK_CLOSE_RADIUS = 4.5
```

Add exported type:
```luau
export type CloneReadyPose = {
	pitchRad: number,
	rollRad: number,
	bobY: number,
}
```

Add 3 exported functions:
1. **`BossGimmickRules.resolveSpearHitWeight(weaponType: string?, moveKey: string?): number`**
   - Balances `P034` White Spear (`6 * N` hit count) across all 4 weapons so slow heavy weapons (Greatsword/Hammer) can clear solo within `6.0s`:
     - Base weight by `weaponType`:
       - `"DualBlades"` → `1`
       - `"Staff"` → `2`
       - `"Hammer"` → `2`
       - `"Greatsword"` → `2`
       - Any other / `nil` → `1`
     - Heavy / Charge / Special `moveKey` bonus (case-insensitive substring or exact match):
       - If `moveKey` contains `"Charge3"` or `"Overdrive"` or `"Special"`: return `math.max(base + 2, 3)` (e.g. `DualBlades Special` → `3`, `Greatsword Charge3` → `4`, `Hammer Charge2` below → `3`).
       - Else if `moveKey` contains `"Charge2"` or `"Heavy"` or `"Finisher"`: return `base + 1` (e.g. `DualBlades` → `2`, `Greatsword/Hammer/Staff` → `3`).
       - Else if `moveKey` contains `"Charge1"`: return `math.max(base, 2)`.
       - Else: return `base`.
   - Always returns a finite integer `>= 1` and `<= 4`.

2. **`BossGimmickRules.isTargetInAttackArc(attackerX: number, attackerZ: number, lookDirX: number, lookDirZ: number, targetX: number, targetZ: number, range: number, halfAngleDeg: number?): boolean`**
   - Rejects non-finite inputs or `range <= 0` → returns `false`.
   - Computes `dx = targetX - attackerX`, `dz = targetZ - attackerZ`, `d = math.sqrt(dx * dx + dz * dz)`.
   - If `d > range` → returns `false`.
   - If `d <= BossGimmickRules.MELEE_GIMMICK_CLOSE_RADIUS (4.5)` → returns `true` (point-blank overlap always connects regardless of facing).
   - Normalizes `(lookDirX, lookDirZ)`. If `lookLen <= 1e-6`, treats facing as invalid → returns `false`.
   - Computes `cosAngle = (dx / d) * (lookDirX / lookLen) + (dz / d) * (lookDirZ / lookLen)`.
   - `halfDeg = math.clamp(finiteOr(halfAngleDeg, BossGimmickRules.MELEE_GIMMICK_HALF_ANGLE_DEG), 5, 180)`.
   - Returns `cosAngle >= math.cos(math.rad(halfDeg)) - 1e-6`.

3. **`BossGimmickRules.computeCloneReadyPose(elapsedSec: number): CloneReadyPose`**
   - Pure mathematical pre-dash crouched sway pose for B9F (`P044`) / B15F (`P061`) boss clones waiting to lunge:
     - `t = math.max(0, finiteOr(elapsedSec, 0))`
     - `pitchRad = -0.28 + math.sin(t * 7.5) * 0.05` *(hunched forward ~16° with tense breathing pulse)*
     - `rollRad = math.sin(t * 6.5) * 0.14` *(rhythmic side-to-side body sway ±8°)*
     - `bobY = math.abs(math.sin(t * 6.5)) * 0.35` *(low knee-bounce crouch bob)*
   - Always returns finite numbers (`pitchRad < 0`, `math.abs(rollRad) <= 0.15`, `bobY >= 0`).

---

### 3.2 `BossTelegraphController.luau` — Package B Visibility & Burst Pooling
Keep all existing 4-layer telegraph contracts, `trackedClones`, `trackedMovingRings`, and packet handlers intact!
1. **Bright-Biome Contrast Upgrade (Snow/Sand Readability)**:
   - Tighten `FOOTPRINT_TRANSPARENCY` from `0.62` → `0.48` and `FILL_TRANSPARENCY` from `0.42` → `0.32`, and darken `BACKING_COLOR` to `Color3.fromRGB(10, 15, 28)` (`BACKING_WIDTH = 0.95`) so red/amber/violet/cyan rims and fills pop sharply even on bright snow (`B13F–B15F`) and sand (`B7F–B9F`).
2. **`-0.20s` Peak Rim Pulse**:
   - When `record.flashed` triggers at `now >= record.hitStartServerTime - PEAK_LEAD_SEC`, in addition to setting `part.Color = WHITE` and `part.Transparency = 0`, widen each rim bar's X thickness by `1.6x` (and for `invertedDanger.outerRim` too) so the "dodge now!" beat reads unmistakably even without sound.
3. **Burst Part Object Pooling**:
   - Replace per-burst `Instance.new` / `folder:Destroy()` in `spawnBurst` and `destroyBursts` / `onRender` with a reusable pool (`burstPillarPool: { Part }`, `burstSparkPool: { Part }`, `MAX_BURST_POOL = 64`, parked at `FAR_AWAY = CFrame.new(0, -10000, 0)` with `Parent = nil`).
   - On burst expiry or `destroyBursts` / `clearAll`: return parts to their pool instead of destroying them; on `BossTelegraphController.destroy()`: destroy all pooled parts and clear the pools so zero instances leak.

---

### 3.3 `VfxManager.luau` — Package B Dual-Beam, Crescent Arc Slash & Gimmick Hit Preset
Keep all existing manifests, `VfxContractRules` lookups, budgets, and pooling intact!
1. **Local Gimmick Hit Preset (`VFX_Boss_GimmickHit`)**:
   - Add `VFX_Boss_GimmickHit` to `PRESETS` (`color = Color3.fromRGB(125, 211, 252)`, `count = 16`, `size = 0.7`, `speed = 18`, `ringDiameter = 6`, `upward = true`), `HIT_SLASH_VFX["VFX_Boss_GimmickHit"] = 0.16`, and register a local `entriesByName["VFX_Boss_GimmickHit"]` entry (`category = "Combat"`, `essential = true`, `defaultLifetimeSec = 0.35`, `throttleSec = 0.04`) right after the `VfxContractRules` manifest loops so `VfxContractRules.luau` counts stay untouched.
2. **Crescent Arc Slash (`VFX_Boss_CloneStrike`)**:
   - Add `VFX_Boss_CloneStrike` to `HIT_SLASH_VFX` (or a dedicated `ARC_SLASH_VFX` map) and spawn a **5-segment curved crescent neon arc** (radius `6.5`, fanned across `-60°..+60°`) that sweeps outward and fades over `0.24s` via `TweenService`, properly cleaned up in `burst.release`.
3. **Dual-Layer Energy Beam (`VFX_Boss_BeamStream`, `VFX_Boss_ClimaxBeam`)**:
   - In `spawnWhitebox`, when `vfxName == "VFX_Boss_BeamStream" or vfxName == "VFX_Boss_ClimaxBeam"`, spawn a **2-layer `Beam`** (anchor part with two `Attachment`s spanning `0..48` studs along `cframe.LookVector`: outer colored beam `Width = 4.2` + bright white core beam `Width = 1.6`, `LightEmission = 1`), tweening its width down to `0` over `0.38s` and destroying/cleaning up cleanly inside `burst.release`.

## 4. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/BossGimmickRules.spec.luau` tests:
  - `resolveSpearHitWeight` for all 4 weapons (`DualBlades`, `Staff`, `Hammer`, `Greatsword`), light vs `Charge1/Charge2/Charge3/Special`, and invalid/`nil` inputs.
  - `isTargetInAttackArc` for front hit, side edge inside/outside `±80°`, behind miss beyond `4.5` studs, point-blank `<= 4.5` studs behind hit, out-of-range miss, zero look vector, and NaN/Inf inputs.
  - `computeCloneReadyPose` returns finite forward crouch (`pitchRad < 0`), oscillating sway (`rollRad` changes sign across time), and non-negative `bobY >= 0`, plus safe negative/NaN `elapsedSec` clamping.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content checks + all `lune` tests).
- [x] Zero Roblox engine globals in `BossGimmickRules.luau`, and zero changes to `VfxContractRules.luau` or server adapters.

## 5. Handoff Prompt (Copy & Paste into Cursor)
> **Recommended Cursor Model**: **`Grok 4.7 High`** *(if verification fails after 1 retry, stop and hand back to Antigravity `Gemini Neon`)*
```text
Read docs/tasks/TASK-184.md and implement strictly within its Scope & Files and Data Contracts.
Follow AGENTS.md: BossGimmickRules.luau must stay --!strict 100% pure Luau with zero Roblox engine globals; BossTelegraphController.luau and VfxManager.luau must clean up all pooled parts, beams, and tweens with zero leaks.
Do NOT modify anything listed under Out of Scope (especially do not touch DungeonRuntimeAdapter.luau, CombatRuntimeAdapter.luau, VfxContractRules.luau, Excel/CSV tables, or docs/HANDOFF.md).
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossGimmick -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-184.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
