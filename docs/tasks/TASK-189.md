# TASK-189: Stage 1A — Boss Telegraph 2D VFX Texture Pack, Studio Upload & `TelegraphVfxAssets` Registry

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(2D VFX texture generation, alpha-gradient authoring, flipbook sheets, and Roblox Studio MCP `upload_image` registration per `AGENTS.md`)*
- **Fallback Escalation**: Antigravity (`Gemini Neon`) for registry/preloader code issues if needed.
- **Depends On**: None (first ticket of the Boss Floor Telegraph Visual Upgrade series: `TASK-189` → `TASK-193`)
- **Status**: DONE (13/13 PNGs uploaded and registered, verify.ps1 exit 0, 1014/1014 tests passed across 109 files)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Generate and upload a cohesive, tint-ready grayscale/white alpha 2D VFX texture pack (`assets/textures/vfx/telegraph/*.png`) inspired by Aion 2 floor telegraphs, register all uploaded `rbxassetid://` IDs in a central `TelegraphVfxAssets.luau` module (mirroring `UiSkinAssets.luau`), and wire them into `UiAssetPreloader.luau` so boss telegraphs render with zero texture pop-in.

## 2. Scope & Files
### Create / Modify
- `assets/textures/vfx/telegraph/*.png` *(NEW: 13 source PNG textures listed in Section 4.1)*
- `src/ReplicatedStorage/Core/TelegraphVfxAssets.luau` *(NEW: central immutable registry of uploaded texture IDs + metadata, with graceful `""` fallback when `assetId == 0`)*
- `src/ReplicatedStorage/Core/UiAssetPreloader.luau` *(append `TelegraphVfxAssets.getAssetIds()` inside `collectAllNumericIds()`)*
- `tests/unit/TelegraphVfxAssets.spec.luau` *(NEW: Lune unit tests validating registry keys, ID formatting, nil/unknown handling, and `getAssetIds()` sorting)*

### Out of Scope (Do NOT touch)
- `BossTelegraphController.luau`, `VfxManager.luau`, or `Shared/Rules/TelegraphVisualRules.luau` — handled in `TASK-190` and `TASK-191`.
- Blender 3D telegraph meshes — handled in `TASK-192`.
- `default.project.json`, server files, Excel sheets, `WildHunter.csv`, or `docs/HANDOFF.md`.

## 3. Reference (Existing Repo Conventions)
- Registry pattern: `src/ReplicatedStorage/Core/UiSkinAssets.luau` (`table.freeze`, `assetId`, `image = "rbxassetid://" .. id`, `get(key)`, `getAssetIds()`).
- Preloader integration: `src/ReplicatedStorage/Core/UiAssetPreloader.luau` (`collectAllNumericIds`).
- Studio upload workflow: `docs/tasks/TASK-107.md` (`upload_image` via Roblox Studio MCP).

## 4. Specification & Data Contracts

### 4.1 Required 2D VFX Textures (`assets/textures/vfx/telegraph/`)
All textures MUST be **pure white (`#FFFFFF`) luminance with clean premultiplied/straight alpha transparency on a transparent background** (except where dark contrast shadow is explicitly noted), so runtime `Color3` tinting (`Unblockable` Crimson, `Blockable` Amber, `Jump` Violet, `SafeArea` Ice Cyan, `GazeBlue`) stays vibrant and clean without hue distortion.

| Key | Filename | Resolution | Tiling / Layout | Visual Design Spec |
|---|---|---:|---|---|
| `RimCurtain` | `tg_rim_curtain.png` | `512×128` | Horizontal seamless (`U` tiles) | Vertical energy curtain for `Beam`: razor-bright bottom base line (`y=100%`) fading smoothly upward to `0%` alpha at top, subtle diagonal energy streaks/scanlines |
| `LineChevron` | `tg_line_chevron.png` | `256×512` | Vertical seamless (`V` scrolls) | Crisp glowing forward chevrons (`>>>`) spaced cleanly with soft halo for `Line`/`Cross`/`Star` scrolling direction `Beam` |
| `FillGridNoise` | `tg_fill_grid_noise.png` | `512×512` | Seamless both axes | Subtle holographic hex/diagonal hazard grid + soft energy noise (`alpha 0.15..0.55`) so ground footprints read like projected energy instead of flat plastic |
| `DiscRadial` | `tg_disc_radial.png` | `512×512` | Single centered disc | Soft-transparent center (`alpha ~0.12`) ramping smoothly to luminous outer rim (`alpha ~0.88`) with crisp inner concentric ring accent (`Circle` / `SafeArea`) |
| `DonutRing` | `tg_donut_ring.png` | `512×512` | Single centered ring | Clean radial ring mask with soft inner/outer feathered glow edges for `Donut` / `ExpandingJumpRing` ground base |
| `JumpWaveWall` | `tg_jump_wave_wall.png` | `512×256` | Horizontal seamless (`U` tiles) | Undulating horizontal energy shockwave wall: intense bright crest line near top (`y~15%`), turbulent vertical energy ripples below, soft fade at bottom/top edges |
| `BurstShockwave4x4` | `tg_burst_shockwave_4x4.png` | `1024×1024` | `4×4` Flipbook (`256×256`/frame) | 16-frame expanding circular shockwave burst + radial energy streaks, starting tight at frame 1 and dissipating cleanly by frame 16 (zero edge clipping) |
| `DecalCrack` | `tg_decal_crack.png` | `512×512` | Single centered decal | Dark charred stone fissures radiating from center with subtle ember/glow inner edge (Physical / Earth aftermath) |
| `DecalScorch` | `tg_decal_scorch.png` | `512×512` | Single centered decal | Radial blast scorch mark + glowing molten cracks (Fire / Volcanic aftermath) |
| `DecalFrost` | `tg_decal_frost.png` | `512×512` | Single centered decal | Sharp crystalline frost star/ice fracture pattern with soft mist halo (Frost / Ice aftermath) |
| `DecalVenom` | `tg_decal_venom.png` | `512×512` | Single centered decal | Organic acid-corroded splash rings + bubbling splatter edge (Venom / Poison aftermath) |
| `MarkerBlockable` | `tg_marker_blockable.png` | `256×256` | Single centered icon | Crisp minimalist glowing shield/parry chevron emblem for `Blockable` accessibility indicator |
| `MarkerSafeInward` | `tg_marker_safe_inward.png` | `256×256` | Single centered icon | Crisp inward-pointing 4-way entry chevrons (`→○←`) for `SafeArea` accessibility indicator |

### 4.2 `TelegraphVfxAssets.luau` Data Contract
```luau
--!strict
export type TextureKey =
	"RimCurtain"
	| "LineChevron"
	| "FillGridNoise"
	| "DiscRadial"
	| "DonutRing"
	| "JumpWaveWall"
	| "BurstShockwave4x4"
	| "DecalCrack"
	| "DecalScorch"
	| "DecalFrost"
	| "DecalVenom"
	| "MarkerBlockable"
	| "MarkerSafeInward"

export type MeshKey = "Disc" | "Donut" | "Cone" | "ShockwaveRing"

export type TextureAssetInfo = {
	key: TextureKey,
	assetId: number,
	image: string, -- "" when assetId <= 0, else "rbxassetid://<id>"
	width: number,
	height: number,
	flipbookRows: number?, -- 4 for BurstShockwave4x4
	flipbookCols: number?, -- 4 for BurstShockwave4x4
}

export type MeshAssetInfo = {
	key: MeshKey,
	assetId: number,
	meshId: string, -- "" when assetId <= 0 (populated in TASK-192)
}

-- Exported API:
-- TelegraphVfxAssets.Textures: { [string]: TextureAssetInfo }
-- TelegraphVfxAssets.Meshes: { [string]: MeshAssetInfo } -- initialized with assetId = 0 for TASK-192
-- TelegraphVfxAssets.getTexture(key: string): TextureAssetInfo?
-- TelegraphVfxAssets.getTextureUrl(key: string): string -- returns "" if unknown or assetId <= 0
-- TelegraphVfxAssets.getMesh(key: string): MeshAssetInfo?
-- TelegraphVfxAssets.getMeshUrl(key: string): string -- returns "" if unknown or assetId <= 0
-- TelegraphVfxAssets.getAssetIds(): { number } -- sorted positive numeric IDs across Textures (for preloading)
```

### 4.3 Rules & Edge Cases
1. Pure Luau compatibility: `TelegraphVfxAssets.luau` MUST have **zero Roblox engine globals** (no `game`, `Instance`, `Rect`) so Lune unit tests can `require` it directly.
2. Upload all 13 PNGs via Roblox Studio MCP (`upload_image`) and populate their live positive integer `assetId`s in `TelegraphVfxAssets.Textures`. Leave `TelegraphVfxAssets.Meshes` entries at `assetId = 0` (reserved for `TASK-192`).
3. `getTexture` / `getMesh` return `nil` for unknown keys or keys with `assetId <= 0`. `getTextureUrl` / `getMeshUrl` return `""` safely.
4. `getAssetIds()` returns strictly positive integer IDs sorted ascending with no duplicates.

## 5. Acceptance Criteria (Automated Tests + Asset Verification)
- [ ] All 13 PNG files exist under `assets/textures/vfx/telegraph/` with crisp transparency and correct dimensions.
- [ ] All 13 PNGs uploaded via Roblox Studio MCP and their real `assetId`s recorded in `src/ReplicatedStorage/Core/TelegraphVfxAssets.luau`.
- [ ] `UiAssetPreloader.luau` includes `TelegraphVfxAssets.getAssetIds()` in `collectAllNumericIds()`.
- [ ] `tests/unit/TelegraphVfxAssets.spec.luau` verifies all 13 texture keys, 4 mesh placeholder keys, `getTextureUrl` formatting, unknown key fallback, and sorted `getAssetIds()`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content checks + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Codex (GPT-6.3 Astra)`** *(2D VFX texture generation + Roblox Studio MCP upload)*
```text
Read docs/tasks/TASK-189.md and implement strictly within its Scope & Files and Data Contracts.
Generate all 13 tint-ready 2D VFX PNG textures under assets/textures/vfx/telegraph/ matching the exact resolution, tiling, and alpha specifications in Section 4.1, upload them via Roblox Studio MCP (upload_image), and register all uploaded assetIds in src/ReplicatedStorage/Core/TelegraphVfxAssets.luau (plus hook into UiAssetPreloader.luau and write tests/unit/TelegraphVfxAssets.spec.luau).
Do NOT modify BossTelegraphController.luau, VfxManager.luau, or anything listed under Out of Scope. Do NOT update docs/HANDOFF.md.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
On exit 0, update `Status` in `docs/tasks/TASK-189.md` to `DONE` (with pass totals) and list the uploaded AssetIds and changed files concisely.
```
