# TASK-190: Stage 1B — Pure `TelegraphVisualRules` & Client Telegraph Visual Upgrade (Vertical Rim Curtain, Gradient Fill, Leading Wavefront, Scrolling Chevrons & Lock Snap)

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Depends On**: `TASK-189` (`TelegraphVfxAssets.luau` + uploaded 2D textures)
- **Status**: DONE (verify.ps1 exit 0, 1020/1020 tests passed across 110 files)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Upgrade WildHunter's boss ground telegraphs (Layers 1–3) from flat `SmoothPlastic` slabs and static `Neon` sticks to Aion 2–grade luminous telegraphs featuring `Beam` vertical energy rim curtains, unlit gradient/grid textured surfaces, a razor-sharp luminous countdown leading edge, GPU-scrolling directional chevrons, biome contrast backing, and crisp `Lock` snap feedback.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/TelegraphVisualRules.luau` *(NEW — 100% pure Luau visual state, contrast, curtain, and animation math)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau` *(apply Stage 1 Layer 1–3 visual upgrades using `TelegraphVisualRules` + `TelegraphVfxAssets`)*
- `tests/unit/TelegraphVisualRules.spec.luau` *(NEW — deterministic Lune unit tests for every rule & edge case)*

### Out of Scope (Do NOT touch)
- Layer 4 `spawnBurst` detonation overhaul, ground aftermath decals, and 3D `ExpandingJumpRing` wave wall — handled in `TASK-191`.
- Blender 3D `MeshPart` (`ForceField`) rendering and boss element theme branching — handled in `TASK-192` & `TASK-193`.
- Server files (`DungeonRuntimeAdapter.luau`, `DungeonRuntimeDomain.luau`), `BossPatternStageRules.luau`, `VfxManager.luau`, Excel sheets, `WildHunter.csv`, or `docs/HANDOFF.md`.

## 3. Reference (Existing Codebase)
- Current renderer: `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau` (`createFill`, `layoutFill`, `drawMarkers`, `createRecord`, `updateRecord`, `onPacket` `Lock` handler).
- Uploaded textures: `src/ReplicatedStorage/Core/TelegraphVfxAssets.luau` (`RimCurtain`, `LineChevron`, `FillGridNoise`, `DiscRadial`, `DonutRing`, `MarkerBlockable`, `MarkerSafeInward`).
- Biome resolver: `src/ReplicatedStorage/Shared/Rules/EnvironmentRules.luau` (`resolveBiomeId`).

## 4. Specification & Data Contracts

### 4.1 Pure Module: `src/ReplicatedStorage/Shared/Rules/TelegraphVisualRules.luau`
- **100% pure Luau** (`--!strict`; ZERO `game`, `workspace`, `RunService`, `Players`, `os.time()`, `math.random()`, `Instance`).
- **Sibling Module Dual-Import** (mandatory if importing `EnvironmentRules`):
  ```luau
  local loadModule = require :: any
  local EnvironmentRules = if script
      then require((script.Parent :: any).EnvironmentRules)
      else loadModule("./EnvironmentRules")
  ```
- **Exported Types & Functions**:
  ```luau
  export type FillVisualState = {
      fillTransparency: number,       -- ramps 0.68 (start) -> 0.24 (near hitStart)
      footprintTransparency: number,  -- steady base visibility adjusted for biome contrast
      leadingEdgeWidth: number,       -- studs (0.28..0.55)
      leadingEdgeTransparency: number,-- 0.04..0.18
      peakPulseAlpha: number,         -- [0, 1] high-frequency pulse inside last 0.25s before hitStart
      lockSnapScale: number,          -- 1.06 -> 1.0 over 0.12s right after Lock transition
      lockFlashAlpha: number,         -- [0, 1] crisp rim highlight decaying over 0.12s after Lock
  }

  export type VerticalCurtainSpec = {
      enabled: boolean,               -- false only when reducedVfx == true
      heightStuds: number,            -- 1.15 normal, 1.35 SafeArea/Jump, 0.90 while unlocked
      baseTransparency: number,       -- 0.16 locked / 0.36 tracking
      textureSpeed: number,           -- 1.8 normal, 2.6 SafeArea/Jump
      segments: number,               -- clamped segment count for Circle/Donut/Cone arcs
  }

  export type BiomeBackingSpec = {
      backingTransparency: number,    -- darker backing on bright FrostAbyss (0.20) & warm VolcanicDepths (0.22) vs Forest (0.38)
      backingWidthMult: number,       -- 1.25 on Frost/Volcanic, 1.0 otherwise
      footprintContrastBoost: number, -- additive transparency reduction (0.0..0.10) on bright snow
  }

  function TelegraphVisualRules.computeFillVisualState(
      progress: number,
      isLocked: boolean,
      timeToHitSec: number,
      timeSinceLockSec: number?,
      reducedVfx: boolean?
  ): FillVisualState

  function TelegraphVisualRules.computeVerticalCurtainSpec(
      defenseTag: string,
      isLocked: boolean,
      reducedVfx: boolean?,
      isMobile: boolean?
  ): VerticalCurtainSpec

  function TelegraphVisualRules.resolveBiomeBackingSpec(activeFloor: number?): BiomeBackingSpec
  ```
- **Formulas & Edge Cases**:
  1. `progress` clamped to `[0, 1]` (NaN/Inf -> `0`). `fillTransparency = 0.68 - 0.44 * (progress ^ 0.85)`.
  2. When `timeToHitSec` is in `(0, 0.25]` and `not reducedVfx`: `peakPulseAlpha = 0.5 + 0.5 * math.sin((0.25 - timeToHitSec) * math.pi * 16)`. Otherwise `0`.
  3. When `timeSinceLockSec` is finite and in `[0, 0.12)`: `u = 1 - timeSinceLockSec / 0.12`; `lockSnapScale = 1 + 0.06 * u`; `lockFlashAlpha = u`. Otherwise `lockSnapScale = 1`, `lockFlashAlpha = 0`.
  4. `computeVerticalCurtainSpec`: returns `enabled = false` when `reducedVfx == true`; on `isMobile == true`, caps arc segments to `24` (vs `36` on PC).
  5. `resolveBiomeBackingSpec`: uses `EnvironmentRules.resolveBiomeId(activeFloor)`:
     - `"FrostAbyss"` → `backingTransparency = 0.20`, `backingWidthMult = 1.25`, `footprintContrastBoost = 0.08`
     - `"VolcanicDepths"` → `backingTransparency = 0.22`, `backingWidthMult = 1.25`, `footprintContrastBoost = 0.05`
     - `"SunlitCanyon"` → `backingTransparency = 0.30`, `backingWidthMult = 1.10`, `footprintContrastBoost = 0.03`
     - All others (`"ForestCavern"`, `"MossyMire"`, `"Lobby"`, `nil`) → `backingTransparency = 0.38`, `backingWidthMult = 1.0`, `footprintContrastBoost = 0`.

### 4.2 Client Renderer Upgrades in `BossTelegraphController.luau`
1. **Layer 1 — Vertical Energy Rim Curtain (`Beam`)**:
   - Alongside the ground `Neon` rim bars, build a `Beam` perimeter curtain (`LightEmission = 1`, `FaceCamera = false`, `Texture = TelegraphVfxAssets.getTextureUrl("RimCurtain")`, `TextureMode = Enum.TextureMode.Wrap`, `TextureLength = 8`, `TextureSpeed = curtainSpec.textureSpeed`, `Transparency = NumberSequence.new({ (0, baseT), (0.35, baseT + 0.25), (1, 1) })`) anchored between bottom (`floorY + 0.12`) and top (`floorY + 0.12 + curtainSpec.heightStuds`) `Attachment` pairs along outline vertices.
   - Skip curtain creation cleanly when `curtainSpec.enabled == false` (`ReducedVfx`).
   - All curtain `Attachment`/`Beam` instances parent inside `record.folder` so `destroyRecord` cleans them up with zero leaks; include carrier part in `staticParts` when `not locked` so boss-following telegraphs move smoothly at 60FPS.
2. **Layer 2 & Layer 3 — Unlit Textured Surfaces + Luminous Leading Wavefront Edge**:
   - Replace the flat `SmoothPlastic` look on footprints & fills:
     - For `Circle` (full disc), `Rect`/`Line`/`Cross`/`Star`, and `Donut` carrier surfaces: attach an unlit top-facing `SurfaceGui` (`Face = Enum.NormalId.Top`, `LightInfluence = 0`, `Brightness = 2.0`, `SizingMode = Enum.SurfaceGuiSizingMode.FixedSize`, `CanvasSize = Vector2.new(256, 256)` — low fixed raster budget for mobile!) displaying `TelegraphVfxAssets.getTextureUrl("DiscRadial")` / `"DonutRing"` / `"FillGridNoise"` tinted to `palette.base` / `palette.accent` with `BackgroundTransparency = 1`, and hide the underlying carrier Part (`Transparency = 1`). When `textureUrl == ""` (offline fallback), gracefully keep `SmoothPlastic` slab!
     - For multi-wedge `Cone`/`Pizza` fills where `SurfaceGui` per wedge is noisy, apply `Material = Enum.Material.Neon` with high transparency (`0.72 → 0.42` via `FillVisualState`) + subtle top `Texture` (`FillGridNoise`) so wedges never look like opaque lit plastic.
   - **Leading Wavefront Edge**: On every active countdown `FillLayer`, render a crisp high-luminance `Neon` leading edge (`palette.accent` lerped toward `WHITE` near peak) right at the `progress` front boundary:
     - `Line`/`Rect`/`Cross`/`Star`: glowing cross-bar perpendicular to `dir` at `from + (to - from) * progress`.
     - `Circle`/`Cone`/`Donut`/`Pizza`: glowing arc segments at `radius = inner + (outer - inner) * progress`.
   - Dynamically update `fillTransparency` and `peakPulseAlpha` every frame in `updateRecord`.
3. **Directional Scrolling Markers**:
   - On `Line`/`Cross`/`Star` pieces, replace the static `Part` chevron loop in `drawMarkers` with a single `Beam` running along the arm centerline (`LightEmission = 1`, `Texture = TelegraphVfxAssets.getTextureUrl("LineChevron")`, `TextureMode = Enum.TextureMode.Wrap`, `TextureLength = 6`, `TextureSpeed = 2.2`, `Width0 = Width1 = math.clamp(piece.halfWidth * 1.15, 1.8, 5.5)`). Fall back to existing chevron bars only if `LineChevron` URL is `""`.
   - Keep `SafeArea` inward chevrons and `Blockable` markers readable (colorblind/silent contract preserved 100%).
4. **`Lock` Snap Feedback**:
   - Track `lockedAt: number?` on `Record`. When `onPacket` transitions `previous.locked` from `false` to `true`, stamp `previous.lockedAt = Workspace:GetServerTimeNow()`.
   - In `updateRecord`, read `lockFlashAlpha` from `TelegraphVisualRules.computeFillVisualState` and momentarily brighten `record.rim` + `curtain` toward `WHITE` while snapping tracking opacity (`0.36`) to locked solid opacity (`0.12`).
5. **Biome Contrast Backing**:
   - Read `Players.LocalPlayer:GetAttribute("ActiveDungeonFloor")` and apply `TelegraphVisualRules.resolveBiomeBackingSpec(floor)` to `BACKING_WIDTH` and backing transparency.

## 5. Acceptance Criteria (Automated Tests + Pending Studio Check)
- [ ] `tests/unit/TelegraphVisualRules.spec.luau` covers progress ramp, NaN/out-of-bounds clamping, peak pulse window `(0, 0.25]`, lock-snap window `[0, 0.12)`, `ReducedVfx` / `isMobile` curtain budgets, and all 5 biome backing presets.
- [ ] `TelegraphVisualRules.luau` contains zero Roblox engine globals and uses the dual-import pattern.
- [ ] `BossTelegraphController.luau` preserves 100% of existing packet handling, follow interpolation, `InvertedDanger`, `RotateSweep`, `Sweep`, and cleanup on `Cancel`/`End`/respawn/floor leave.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content checks + all `lune` tests).
- [ ] **Pending User Studio Check**: Inspect B1F (Circle/Donut/Cross), B2F (Line Lock snap + scrolling chevrons), B10F (`VolcanicDepths` contrast), and B13F (`FrostAbyss` contrast) with `ReducedVfx` OFF and ON.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`** *(requires `TASK-189` DONE first)*
```text
Read docs/tasks/TASK-190.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify Layer 4 spawnBurst, ExpandingJumpRing 3D wall, server files, or anything listed under Out of Scope. Do NOT update docs/HANDOFF.md.
Ensure TelegraphVisualRules.luau is 100% pure Luau (zero Roblox globals) with sibling dual-import.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Telegraph -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-190.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
