# TASK-193: Stage 3B — `ForceField` UV Mesh Telegraph Renderer & Boss Element/Biome Theme Branching

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Depends On**: `TASK-191` (Stage 2 Impact/3D Jump Wave) AND `TASK-192` (Uploaded UV Telegraph Meshes in `TelegraphVfxAssets.Meshes`)
- **Status**: DONE (verify.ps1 exit 0, 1030/1030 tests passed across 110 files)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Replace segmented multi-part `Circle`, `Donut`, `Cone`, and shockwave geometry in `BossTelegraphController.luau` with single GPU-efficient `Enum.Material.ForceField` UV-mapped `MeshPart`s (loaded once via `AssetService:CreateMeshPartAsync` with automatic fallback), and branch Layer 4 detonation bursts, aftermath decals, and surface energy accents across 5 boss element themes (`Physical`, `Venom`, `Earth`, `Fire`, `Frost`) while strictly preserving `DefenseTag` readability hues.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/TelegraphVisualRules.luau` *(add pure `BossElementTheme` resolver, element theme palette/decal specs, and `MeshPart` scale math for `Disc`/`Donut`/`Cone`/`ShockwaveRing`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau` *(async template cache via `AssetService:CreateMeshPartAsync`, `ForceField` mesh rendering + pooling, and element-themed L4 bursts & aftermath decals)*
- `tests/unit/TelegraphVisualRules.spec.luau` *(add full Lune unit tests for element theme routing, `DefenseTag` preservation, and mesh scale math)*

### Out of Scope (Do NOT touch)
- Server hit judgment (`BossPatternStageRules.luau`, `DungeonRuntimeAdapter.luau`, `DungeonRuntimeDomain.luau`).
- `default.project.json`, `TelegraphVfxAssets.luau`, Excel sheets, `WildHunter.csv`, or `docs/HANDOFF.md`.

## 3. Reference (Existing Codebase)
- `src/ReplicatedStorage/Core/TelegraphVfxAssets.luau` (`Meshes`: `Disc`, `Donut`, `Cone`, `ShockwaveRing`; `Textures`: `DecalCrack`, `DecalScorch`, `DecalFrost`, `DecalVenom`, `DiscRadial`, `DonutRing`, `FillGridNoise`, `JumpWaveWall`).
- `src/ReplicatedStorage/Shared/Rules/EnvironmentRules.luau` (`resolveBiomeId`: Floors `1..3` ForestCavern, `4..6` MossyMire, `7..9` SunlitCanyon, `10..12` VolcanicDepths, `13..15` FrostAbyss).
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau` (`createFill`, `layoutFill`, `spawnBurst`, `init`, `destroy`).

## 4. Specification & Data Contracts

### 4.1 Pure Extensions in `TelegraphVisualRules.luau`
```luau
export type BossElementTheme = "Physical" | "Venom" | "Earth" | "Fire" | "Frost"

export type ElementThemeSpec = {
    theme: BossElementTheme,
    aftermathDecalKey: "DecalCrack" | "DecalVenom" | "DecalScorch" | "DecalFrost",
    burstAccentRgb: { r: number, g: number, b: number },   -- spark/ember/shard secondary tint
    residualRgb: { r: number, g: number, b: number },      -- bubbling residual zone particle tint
    forceFieldTextureKey: "FillGridNoise" | "DiscRadial" | "DonutRing",
}

export type ConeMeshTransformSpec = {
    scaleX: number, -- width scale matching tan(halfRad) relative to canonical 90-deg (halfRad = pi/4) mesh
    scaleZ: number, -- radius scale
    useMesh: boolean, -- true when halfAngleDeg in [10, 68]; wider cones fall back cleanly to multi-slice or disc
}

function TelegraphVisualRules.resolveBossElementTheme(
    activeFloor: number?,
    patternCode: string?
): BossElementTheme

function TelegraphVisualRules.resolveElementThemeSpec(
    activeFloor: number?,
    patternCode: string?
): ElementThemeSpec

function TelegraphVisualRules.computeConeMeshTransform(
    radiusStuds: number,
    halfAngleDeg: number
): ConeMeshTransformSpec
```
- **Element Routing Rules & Edge Cases**:
  1. Pattern-specific overrides take precedence over floor biome:
     - `P042` / `P051` (poison pools / cleanse) → `"Venom"`
     - `P022` / `P025` (chill / frost shrink) → `"Frost"`
  2. Otherwise resolve from `EnvironmentRules.resolveBiomeId(activeFloor)`:
     - `"ForestCavern"` / `"Lobby"` / `nil` → `"Physical"` (`DecalCrack`, warm dust/gold sparks `{255, 224, 150}`)
     - `"MossyMire"` → `"Venom"` (`DecalVenom`, toxic emerald-lime sparks `{132, 240, 96}`)
     - `"SunlitCanyon"` → `"Earth"` (`DecalCrack`, ochre-amber shock sparks `{251, 191, 72}`)
     - `"VolcanicDepths"` → `"Fire"` (`DecalScorch`, blazing magma-orange sparks `{255, 118, 42}`)
     - `"FrostAbyss"` → `"Frost"` (`DecalFrost`, ice-cyan crystal sparks `{165, 243, 252}`)
  3. **Gameplay Readability Invariant**: `ElementThemeSpec` MUST NEVER override Layer 1–3 `DefenseTag` base colors (`Unblockable` Red, `Blockable` Amber, `Jump` Violet, `SafeArea` Cyan, `GazeBlue` Blue). Element theming applies strictly to Layer 4 sparks/pillars/aftermath decals and `isResidual` particle accents!
  4. `computeConeMeshTransform(radiusStuds, halfAngleDeg)`:
     - Canonical `Cone` mesh has radius `1.0` and half-angle `45°` (`tan(45°) = 1`).
     - When `halfAngleDeg` is in `[10, 68]` and `radiusStuds > 0`: `useMesh = true`, `scaleZ = radiusStuds`, `scaleX = radiusStuds * math.tan(math.rad(halfAngleDeg))`.
     - Outside `[10, 68]` (e.g., `180°` semicircle or degenerate `<= 0`): `useMesh = false` so `BossTelegraphController` seamlessly falls back to wedge fan rendering with zero silhouette distortion!

### 4.2 Client `ForceField` UV Mesh Renderer in `BossTelegraphController.luau`
1. **Async Template Cache (`init` / `destroy`)**:
   - In `BossTelegraphController.init()`, spawn a non-blocking loader task that calls `pcall(function() return AssetService:CreateMeshPartAsync(Content.fromUri(meshUrl)) end)` (or `InsertService`/fallback if `Content` API differs in target Luau types — guard cleanly via `pcall`) for each of `Disc`, `Donut`, `Cone`, `ShockwaveRing`.
   - Configure each cached template once: `Anchored = true`, `CanCollide = false`, `CanQuery = false`, `CanTouch = false`, `CastShadow = false`, `Material = Enum.Material.ForceField`, `DoubleSided = true`.
   - If any mesh fails to load or has `meshUrl == ""` (e.g., offline Studio), keep `meshTemplates[key] = nil` and fall back 100% seamlessly to Stage 1/2 rendering!
   - Clean up all cached template `MeshPart`s in `BossTelegraphController.destroy()`.
2. **`ForceField` Mesh Rendering**:
   - **Full `Circle` (`isFullDisc`)**: Clone `Disc` template (`TextureID = TelegraphVfxAssets.getTextureUrl("DiscRadial")`, `Color = palette.base/accent`, `Size = Vector3.new(radius * 2, 0.06, radius * 2)`). Reduces base/fill to 1 single `MeshPart` with native Roblox `ForceField` Fresnel + radial shader glow!
   - **`Donut` (when `inner / outer` is within `[0.35, 0.65]` matching canonical 0.5 hole ratio)**: Clone `Donut` template (`TextureID = TelegraphVfxAssets.getTextureUrl("DonutRing")`, `Size = Vector3.new(outer * 2, 0.06, outer * 2)`), cutting ~45 segmented ring parts down to 1 single `MeshPart`! Outside `[0.35, 0.65]` (e.g., thin `ExpandingJumpRing` band), keep exact segmented geometry so visual matches server hitbox 100%.
   - **`Cone` / `Pizza` (when `computeConeMeshTransform(...).useMesh == true`)**: Clone `Cone` template (`TextureID = FillGridNoise`, `Size = Vector3.new(spec.scaleX * 2, 0.06, spec.scaleZ)`), cutting 10–30 `WedgePart`s down to 1 single `MeshPart`!
   - **Layer 4 `ShockwaveRing` Burst**: Clone `ShockwaveRing` template (`Material = Enum.Material.ForceField`, `TextureID = JumpWaveWall`, `Color = elementTheme.burstAccentRgb` blended with `palette.accent`) expanding rapidly outward (`0.2x → 1.0x` of `shockwaveDiameterStuds`) while fading transparency `0.15 → 1.0` over `shockwaveDurationSec`.
3. **Element Theme Wiring**:
   - Read `record.patternCode` (stored on `Record` in `TASK-191`) and `Players.LocalPlayer:GetAttribute("ActiveDungeonFloor")` on `spawnBurst` and `isResidual` creation, then compute `elementSpec = TelegraphVisualRules.resolveElementThemeSpec(activeFloor, record.patternCode)`:
     - Select aftermath decal texture via `TelegraphVfxAssets.getTextureUrl(elementSpec.aftermathDecalKey)`.
     - Tint Layer 4 secondary sparks & `ShockwaveRing` outer flare using `elementSpec.burstAccentRgb` (preserving `palette.base` on core rim/fill).
     - Tint `isResidual` rising particles with `elementSpec.residualRgb`.

## 5. Acceptance Criteria (Automated Tests + Pending Studio Check)
- [ ] `tests/unit/TelegraphVisualRules.spec.luau` verifies all 5 `BossElementTheme` floor ranges, `P042`/`P051`/`P022`/`P025` overrides, `DefenseTag` preservation, and `computeConeMeshTransform` boundaries (`10°`, `45°`, `68°`, `90°`, `0`, `NaN`).
- [ ] `BossTelegraphController.luau` gracefully falls back when mesh templates are unavailable, enforces hitbox-exact silhouette bounds (`Donut` ratio `[0.35, 0.65]`, `Cone` `[10°, 68°]`), and destroys cached templates cleanly on `destroy()`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content checks + all `lune` tests).
- [ ] **Pending User Studio Check**: Verify `ForceField` Fresnel glow & part-count reduction on B1F (Physical crack), B5F (Venom splash), B8F (Earth dust/crack), B11F (Fire magma scorch), and B14F/B15F (Frost crystal shatter), plus `ReducedVfx` toggle.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`** *(requires `TASK-191` and `TASK-192` DONE first)*
```text
Read docs/tasks/TASK-193.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify server hit judgment, default.project.json, TelegraphVfxAssets.luau, or anything listed under Out of Scope. Do NOT update docs/HANDOFF.md.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Telegraph -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-193.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
