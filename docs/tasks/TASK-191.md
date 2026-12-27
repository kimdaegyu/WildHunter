# TASK-191: Stage 2 — Layer 4 Multi-Stage Detonation Impact, Ground Aftermath Decals, 3D `ExpandingJumpRing` Wave Wall & Residual/Breath Polish

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Depends On**: `TASK-190` (`TelegraphVisualRules.luau` + Stage 1 `BossTelegraphController.luau`)
- **Status**: DONE (verify.ps1 exit 0, 1025/1025 tests passed across 110 files)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Replace the whitebox Layer 4 telegraph detonation (floating rim bars + 12 square cubes) with an Aion 2–grade multi-layered impact (flipbook shockwave ring, vertical energy pillar for heavy patterns, stretched radial sparks, brief `PointLight` flash, and fading ground crack/scorch aftermath decals), and upgrade `ExpandingJumpRing` into a 3D vertical energy wave wall matching actual jump clearance height.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/TelegraphVisualRules.luau` *(extend with Layer 4 impact spec, ground aftermath cap/fade rules, and 3D jump wave wall math)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau` *(overhaul `spawnBurst`, upgrade `Sweep` to 3D vertical wave wall, polish `isResidual` & `RotateSweep`)*
- `tests/unit/TelegraphVisualRules.spec.luau` *(add unit tests for Stage 2 pure rules)*

### Out of Scope (Do NOT touch)
- Blender 3D UV telegraph meshes (`TASK-192`) and `ForceField` mesh renderer / per-floor boss element theme branching (`TASK-193`) — use default `"DecalCrack"` / `"DecalScorch"` (heavy) in Stage 2; element branching plugs in cleanly in `TASK-193`.
- Server files, `BossPatternStageRules.luau`, `VfxManager.luau` combat slash/hit VFX, Excel sheets, `WildHunter.csv`, or `docs/HANDOFF.md`.

## 3. Reference (Existing Codebase)
- `BossTelegraphController.luau`: `spawnBurst` (`L1638-L1694`), `updateSweep` (`L861-L915`), `updateRotateSweep` (`L1045-L1085`), `HEAVY_PATTERNS`, `burstSparkPool`.
- `TelegraphVfxAssets.luau`: `BurstShockwave4x4` (4×4 flipbook), `JumpWaveWall`, `DecalCrack`, `DecalScorch`, `FillGridNoise`.
- `BossPatternStageRules.luau`: `DEFAULT_WAVE_HEIGHT = 4.0`, `DEFAULT_RING_THICKNESS = 4.5`.

## 4. Specification & Data Contracts

### 4.1 Pure Extensions in `TelegraphVisualRules.luau`
```luau
export type BurstImpactSpec = {
    shockwaveDiameterStuds: number, -- derived from geometry footprint, clamped [8, 64]
    shockwaveDurationSec: number,   -- 0.34 normal, 0.45 heavy
    pillarHeightStuds: number,      -- 0 for light/SafeArea/ReducedVfx, 18..28 for HEAVY_PATTERNS
    pillarRadiusStuds: number,      -- clamped [2.5, 10]
    sparkCount: number,             -- 0..20 (scaled by mobile & reducedVfx)
    pointLightRange: number,        -- 0 when reducedVfx, else 20..36
    pointLightBrightness: number,   -- 0 when reducedVfx, else 2.2..3.6
    pointLightDurationSec: number,  -- 0.18
    aftermathDurationSec: number,   -- 0 when reducedVfx or SafeArea, else 1.5
    aftermathDiameterStuds: number, -- clamped [8, 48]
    maxConcurrentAftermaths: number,-- 8 mobile / 12 PC
}

export type JumpWaveWallSpec = {
    wallHeightStuds: number,        -- math.clamp(waveHeight * 0.78, 2.4, 3.8)
    crestThicknessStuds: number,    -- 0.32
    textureScrollSpeed: number,     -- 2.8
    wallSegments: number,           -- 24 mobile / 36 PC
    showWallBeam: boolean,          -- false only if reducedVfx == true (keeps crisp raised crest ring)
}

function TelegraphVisualRules.resolveBurstImpactSpec(
    footprintRadiusStuds: number,
    defenseTag: string,
    isHeavy: boolean,
    reducedVfx: boolean?,
    isMobile: boolean?
): BurstImpactSpec

function TelegraphVisualRules.computeJumpWaveWallSpec(
    waveHeightStuds: number?,
    reducedVfx: boolean?,
    isMobile: boolean?
): JumpWaveWallSpec

function TelegraphVisualRules.computeAftermathAlpha(ageSec: number, durationSec: number): number
-- Holds full visibility for first 35% of durationSec, then smoothly fades 1 -> 0 with QuadOut curve.
```
- **Edge Cases**:
  1. `SafeArea` / `Gimmick` telegraphs never spawn heavy pillars or dark scorch aftermath decals (`pillarHeightStuds = 0`, `aftermathDurationSec = 0`).
  2. Non-finite or `<= 0` `footprintRadiusStuds` defaults safely to `8`.
  3. `ReducedVfx == true`: forces `pillarHeightStuds = 0`, `pointLightRange = 0`, `aftermathDurationSec = 0`, and cuts `sparkCount` to `<= 4` (keeps shockwave burst visible so detonation timing stays readable).
  4. `computeAftermathAlpha`: clamps `ageSec <= 0` -> `1`, `ageSec >= durationSec` or `durationSec <= 0` -> `0`.

### 4.2 Client Renderer Upgrades in `BossTelegraphController.luau`
0. **Record Metadata**: Store `patternCode: string?` (`if type(packet.patternCode) == "string" then packet.patternCode else nil`) and `isHeavy: boolean` (`packet.isHazard ~= true and HEAVY_PATTERNS[packet.patternCode] == true`) on `Record` inside `createRecord` so `spawnBurst` can pass exact `isHeavy` into `resolveBurstImpactSpec`.
1. **Layer 4 `spawnBurst` Overhaul**:
   - Remove the 12 square `0.45×0.45×0.45` cube sparks (`takeBurstPart` block loop).
   - **Shockwave Ring**: Spawn a pooled ground burst anchor at detonation center with a `ParticleEmitter` configured with `BurstShockwave4x4` (`FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4`, `FlipbookMode = Enum.ParticleFlipbookMode.OneShot`, `Orientation = Enum.ParticleOrientation.VelocityPerpendicular` emitting straight upward at tiny speed `0.05` so the flipbook lies flat parallel to the floor, `LightEmission = 1`, `Size` ramping to `shockwaveDiameterStuds * 0.5`, `Emit(1)`). Fallback to an expanding thin `Neon` cylinder ring if texture URL is `""`.
   - **Stretched Directional Sparks**: Emit `sparkCount` high-energy sparks from a pooled `ParticleEmitter` (`Squash = NumberSequence.new(0.8)`, `Orientation = Enum.ParticleOrientation.VelocityParallel`, `LightEmission = 1`, `Drag = 4`, `Acceleration = Vector3.new(0, -35, 0)`) tinted `palette.accent → WHITE`.
   - **Vertical Energy Pillar (`HEAVY_PATTERNS` only, `pillarHeightStuds > 0`)**: Spawn a tapered vertical `Beam` column (`FaceCamera = true`, `LightEmission = 1`, `RimCurtain` texture, width ramping down to `0` over `0.32s`) rising from the impact center. Keep `InvertedDanger` (B3F Wolf P036) free of center pillars as already mandated by comment `#7`.
   - **Momentary `PointLight` Flash**: Attach a `PointLight` (`Color = palette.accent`, `Range`, `Brightness`) fading linearly to `0` over `pointLightDurationSec` in `onRender`.
   - **Ground Aftermath Decal Pool**: Spawn a flat invisible carrier part (`y = floorY + 0.06`) with top `Decal` (`DecalScorch` for heavy, `DecalCrack` otherwise) fading via `computeAftermathAlpha`. Enforce `maxConcurrentAftermaths` FIFO eviction so spamming patterns never leaks parts, and clear all aftermaths on `clearAll` / `resetState` / `destroy`.
2. **3D `ExpandingJumpRing` Wave Wall (`Sweep`)**:
   - Compute `wallSpec = TelegraphVisualRules.computeJumpWaveWallSpec(geometry.waveHeight, reduced, isMobile)`.
   - Build a circular ring of `Beam` wave wall panels (`bottom y = floorY + 0.10`, `top y = floorY + 0.10 + wallSpec.wallHeightStuds`, `Texture = JumpWaveWall`, `LightEmission = 1`, `TextureSpeed = wallSpec.textureScrollSpeed`, tinted `PALETTES.Jump.base` → `PALETTES.Jump.accent`) plus a crisp bright top crest rim ring (`y = floorY + 0.10 + wallSpec.wallHeightStuds`) moving smoothly outward each frame in `updateSweep`.
   - Under `ReducedVfx`, omit the vertical `Beam` curtain and retain the ground ring + elevated crest indicator so jump clearance remains readable at minimal GPU cost.
3. **`isResidual` (Poison/Fire Zones) & `RotateSweep` (360° Breath) Polish**:
   - On `isResidual` records (`not reduced`), attach a low-rate (`Rate = 8`, `Lifetime = 0.6..1.0`) upward bubbling/ember `ParticleEmitter` across the footprint and slowly scroll the `FillGridNoise` surface texture offset in `onRender`.
   - On `RotateSweep` records (`not reduced`), attach a ground-contact spark `ParticleEmitter` that tracks the outer leading tip of the sweeping cone along the floor (`origin + dir * radius * 0.75`).

## 5. Acceptance Criteria (Automated Tests + Pending Studio Check)
- [ ] `tests/unit/TelegraphVisualRules.spec.luau` verifies `resolveBurstImpactSpec`, `computeJumpWaveWallSpec`, and `computeAftermathAlpha` across normal, heavy, SafeArea, mobile, `ReducedVfx`, and invalid inputs.
- [ ] Zero square white cube parts spawned in `spawnBurst`; all pools (`aftermaths`, `bursts`, `PointLight`, `Sweep` wall beams) clean up on `Cancel`, `End`, `ActiveDungeonFloor` change, respawn, and `destroy()`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content checks + all `lune` tests).
- [ ] **Pending User Studio Check**: Verify B1F heavy slam detonation (shockwave + pillar + `PointLight` + crack/scorch fade), B3F / Tutorial Jump Ring 3D wave wall clearance readability, B4F 360° rotating breath sparks, and B5F residual poison zone bubbling.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`** *(requires `TASK-190` DONE first)*
```text
Read docs/tasks/TASK-191.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT touch Blender meshes, ForceField mesh rendering, element theme branching, server files, or anything listed under Out of Scope. Do NOT update docs/HANDOFF.md.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Telegraph -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-191.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
