# TASK-091: 10-Tier Beast Enclosure Progression (`PenFence_Lv1..10`), 20-Stud Gate Clearance & Tier VFX

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Expand Pen fence progression from 5 tiers to all 10 levels (`PenFence_Lv1..10`, 1:1 per Pen level) matching the approved 10-tier Beast Enclosure concept art, enforce the `20`-stud entrance clearance standard (open-top gates on Lv1–4, 6–7, 9; tall `>= 20`-stud arches on Lv5, 8, 10) so players and full-scale Bosses never hit a low lintel, and add rich tier-specific architectural geometry and performance-budgeted VFX/lighting (respecting `reducedVfx`).

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Table/FacilityUpgradeDataSheet.xlsx` (map `Pen` Level `1..10` 1:1 to `PenFence_Lv1..10`, then run `scripts/sync-content.ps1 -TablesOnly`)
- `src/ReplicatedStorage/Shared/Rules/PenWorldRules.luau`
- `src/ReplicatedStorage/Shared/Rules/PrefabContractRules.luau`
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau` (reducedVfx / distance toggle for fence `ParticleEmitter`s & animated crystals/lights if client-side)
- `tests/unit/PenWorldRules.spec.luau`
- `tests/unit/PrefabContractRules.spec.luau`
- `tests/sim/Zone1EconomyBalance.spec.luau` (update `PenFence_Lv1..10` expectation at line 326)

### Out of Scope (Do NOT touch)
- Unoccupied plot hiding, cage timer UI, or boss drop rates (`TASK-089`).
- Cage carry animations or Boss companion roaming (`TASK-090`).
- Running Roblox Studio MCP generation inside this code-only ticket (authored 3D mesh embellishments are handled separately via `docs/prompts/CURSOR_MCP_PEN_FENCE_10TIERS.md`).

## 3. Reference (Optional — KDS Reuse)
- Follow the exact 1:1 10-level prefab pattern already completed for Training Dummies in `docs/tasks/TASK-084.md`.

## 4. Specification & Data Contracts

### 4.1 Excel Table Update (`FacilityUpgradeDataSheet.xlsx`)
- Update `Pen` rows `Level 1..10` column `PenPrefabName` to 1:1 mapping:
  - `Level 1 -> PenFence_Lv1`
  - `Level 2 -> PenFence_Lv2`
  - ...
  - `Level 10 -> PenFence_Lv10`
- Keep all costs, `PenSlots`, `PenGoldMult`, `PenHatchSpeedMult`, and `Dummy` rows unchanged.
- Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.

### 4.2 Pure 10-Tier Contract & 20-Stud Gate Clearance (`PenWorldRules.luau`, `PrefabContractRules.luau`)
```luau
-- PenWorldRules.luau:
PenWorldRules.MAX_PEN_VISUAL_TIER = 10
PenWorldRules.GATE_MIN_CLEARANCE_STUDS = 20

export type PenFenceGateStyle = "OpenTop" | "TallArch"

export type PenFenceTierSpec = {
	tier: number,
	prefabName: string,
	wallHeight: number,
	gateStyle: PenFenceGateStyle,
	gateClearanceY: number?, -- nil when OpenTop; >= 20 when TallArch
	hasTorches: boolean,
	hasNeonTrim: boolean,
	hasElectricFence: boolean,
	hasSearchlights: boolean,
	hasRuneCrystals: boolean,
	hasHologramBarrier: boolean,
	hasCitadelGoldTrim: boolean,
}

function PenWorldRules.getPenFenceTierSpec(tier: number): PenFenceTierSpec
```
1. **`PenWorldRules.resolvePenTier(penLevel: number, explicitPrefabName: string?): PenTierVisual`**:
   - Clamp `level = math.clamp(math.floor(finiteOr(penLevel, 1)), 1, 10)` -> default `tier = level`, `prefabName = "PenFence_Lv" .. tostring(tier)`.
   - If `explicitPrefabName` is non-empty and ends with `_Lv(%d+)`, parse and clamp `explicitTier` to `1..10` (NOT `1..5`).
2. **`PrefabContractRules.luau`**:
   - `expectedManifest()`: register `PenFence_Lv1` through `PenFence_Lv10` (`for tier = 1, 10 do add("PenFence_Lv" .. tier, "PenFence") end`).
   - `resolvePenFencePrefabName(penLevel, explicitPrefabName)`: 1:1 clamp `1..10` (`PenFence_Lv<1..10>`).
3. **10-Tier Specification Table (`PenWorldRules.getPenFenceTierSpec`) — Matches Approved Concept Art**:
   | Tier | Concept Name | Wall Height | Gate Style | Gate Clearance | Signature Architectural & VFX Features |
   |---|---|---|---|---|---|
   | `1` | Basic Timber | `6.5` | `OpenTop` | `nil` (open) | Rustic vertical timber stakes & horizontal rails, open wooden gate posts |
   | `2` | Reinforced Wood | `7.5` | `OpenTop` | `nil` (open) | Heavy log corner posts, cross-braced wood planks, open reinforced timber gate posts |
   | `3` | Stone & Iron Bar | `8.5` | `OpenTop` | `nil` (open) | Stone base curb + corner stone pillars with **4 corner torches** (flame particles + warm `PointLight`), black iron bar rails |
   | `4` | Fortified Stone | `9.5` | `OpenTop` | `nil` (open) | Thick cut-stone fortress blocks, crenellated top trim, iron gate flanks, entry braziers |
   | `5` | Dark Obsidian & Red Neon | `10.0` | `TallArch` | **`20.0`** | Matte basalt/obsidian fortress wall, recessed crimson `Neon` corner slits, **20-stud tall obsidian arch entrance** (`CanCollide = false` above gate), red glow `PointLight` |
   | `6` | Reinforced Alloy & Electric | `10.5` | `OpenTop` | `nil` (open) | Brushed metal alloy panels with vertical ribs, angled top electric wire frame with periodic spark particles, **4 corner red beacon lights** |
   | `7` | Beast Containment Fortress | `11.5` | `OpenTop` | `nil` (open) | Heavy armored concrete/steel bunker walls, glowing crimson **laser/electric top fence beams**, **4 corner searchlights** (`SpotLight` + translucent light cones), yellow/black hazard trim |
   | `8` | Runic Obsidian | `11.5` | `TallArch` | **`20.0`** | Dark runic stone walls with glowing crimson rune strips, **4 corner floating red crystal spires** + arcane particles, **20-stud tall arched runic portal entrance** with subtle portal aura |
   | `9` | Apex Cyber-Fortress | `12.5` | `OpenTop` | `nil` (open) | Dark titanium cyberpunk fortress with red neon accent lines, **4 tall corner security watchtowers**, translucent crimson **hologram energy barrier panels** along side/back upper walls |
   | `10` | Legendary Beast Citadel | `13.5` | `TallArch` | **`20.0`** | Obsidian & **ornate gilded gold** fortress walls, **4 monumental corner towers with giant glowing red crystals + searchlights**, translucent golden-crimson **hologram energy barriers**, **20-stud tall gilded Beast Citadel Arch Gate** with radiant crest glow & golden spark particles |

### 4.3 10-Tier Builder, 20-Stud Gate & VFX Budget (`LobbyWhiteboxAdapter.luau` + `PenWorldController.client.luau`)
1. **Prefab Priority + Rich Procedural 10-Tier Fallback (`LobbyWhiteboxAdapter.buildWhiteboxFenceTier`)**:
   - `setPlotPenTier` continues cloning `ServerStorage/Prefabs/PenFence_Lv<1..10>` via `PrefabRegistry` when authored, and otherwise calls the upgraded 10-tier `buildWhiteboxFenceTier(width, depth, visual.tier)` driven by `PenWorldRules.getPenFenceTierSpec(tier)`.
   - **20-Stud Gate Rule (Mandatory)**:
     - For `OpenTop` tiers (`1, 2, 3, 4, 6, 7, 9`): do **NOT** create `FenceLintel`! Instead, create distinctive taller flanking gate pillars (`GatePillarLeft`, `GatePillarRight`, height = `wallHeight + 2.0..3.5`) with tier-appropriate caps/lights/torches so the entrance is wide open vertically (`Y = ∞`).
     - For `TallArch` tiers (`5, 8, 10`): build tall flanking gate towers (`GateJamb`, height = `22.5` studs) and place `FenceLintel` / arch header so its **bottom surface sits at `Y = 20.0` studs** (`centerY = 20.0 + lintelHeight / 2`), with **`CanCollide = false`** on the overhead arch/lintel parts so jumping players and 20-stud Bosses never snag.
   - **Performance & Mobile Budget**:
     - Every light (`PointLight` / `SpotLight`) MUST have `Shadows = false` and at most `2–4` lights per fence assembly.
     - Tag every fence `ParticleEmitter` with attribute `PenFenceVfx = true` and store its default `Rate` in attribute `BaseVfxRate` so `PenWorldController.client.luau` scales/disables them cleanly when `ClientSettingsStore.get().reducedVfx == true` (scale rate to `0.25x` or disable non-essential sparks when reduced VFX is enabled).
     - Keep all decorative trim/neon/hologram/beam/crystal parts `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false`; keep only the main solid perimeter walls (`FenceBack`, `FenceLeft`, `FenceRight`, `FenceFrontLeft`, `FenceFrontRight`, `GateJamb`, `CornerPillar`) `CanCollide = true`.
   - **Upgrade Feedback**: Keep `PenVisualTier` updating 1..10 so every Pen level upgrade triggers `SoundManager.playCue("Upgrade")` and `VfxManager.playAt("VFX_Facility_Upgrade", ...)` in `PenWorldController`.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `FacilityUpgradeDataSheet.txt` maps `Pen` Level `1..10` 1:1 to `PenFence_Lv1..PenFence_Lv10`.
- [x] `tests/unit/PenWorldRules.spec.luau` verifies `resolvePenTier` covers `1..10` 1:1 (clamping invalid/out-of-range inputs) and verifies every tier `1..10` from `getPenFenceTierSpec` has either `gateStyle == "OpenTop"` (`gateClearanceY == nil`) or `gateStyle == "TallArch"` with `gateClearanceY >= 20`.
- [x] `tests/unit/PrefabContractRules.spec.luau` verifies `expectedManifest()` includes `PenFence_Lv1..10` and `resolvePenFencePrefabName` maps `1..10` 1:1.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content sync + `lune`).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

`verify.ps1` PASS 593/593 (74 files). Pen levels `1..10` map to `PenFence_Lv1..10`. Open tiers `1, 2, 3, 4, 6, 7, 9` have no lintel. Tall-arch tiers `5, 8, 10` put the lintel bottom at `Y = 20` with `CanCollide = false`. Costs, slots, gold, hatch speed, and Dummy rows are unchanged. Localization stays `387` keys. DataStore schema is unchanged.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-091.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
After editing FacilityUpgradeDataSheet.xlsx, run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Then run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, and report changed files and test summary concisely.
```
