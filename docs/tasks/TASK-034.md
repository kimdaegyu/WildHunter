# TASK-034: Production VFX Pipeline (`Reduced VFX` Aware) & `EquipIcons` 2D Atlas Pack

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(pure VFX budget/contract rules, pooled client VfxManager with whitebox fallbacks, and multi-sheet EquipIcons atlas plumbing)*
- **Status**: DONE
- **Pillar**: Infra / BossAction / HackAndSlash / Idle (Phase 4-C of `docs/ROADMAP_V1.md` — Final Phase 4 Ticket)

## 1. Goal (1-2 sentences)
Build a pure-Luau `VfxContractRules` budget/manifest contract + pooled client `VfxManager` (`ReplicatedStorage/Assets/VFX/` prefab swap with lightweight procedural whitebox fallbacks and `Reduced VFX` / Mobile scaling), and extend the 1024×1024 atlas pipeline with `EquipIcons` (`Weapon` + `ArmorPart` + `Accessory`) + `EquipIconUtil` so Phase 5 Production UI can render all icon categories without individual asset loads.

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Rules/VfxContractRules.luau`
  - 100% pure Luau (`--!strict`, ZERO Roblox globals): defines the 23 Zone 1 VFX names from `docs/ASSET_SPEC.md` §6.3 (`defaultZone1VfxManifest()`), deterministic name resolvers (`resolveHitVfx`, `resolveWeaponTrailVfx`, `resolveTelegraphVfx`, `resolveCageAuraVfx`), `Reduced VFX` + Mobile budget/particle scalers (`computeBudget`, `scaleParticleParams`), and burst throttling (`shouldThrottleSpawn`).
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/VfxManager.luau`
  - Thin client VFX driver:
    - Resolves VFX prefabs under `ReplicatedStorage/Assets/VFX/<vfxName>`; falls back seamlessly to lightweight pooled procedural burst parts / `ParticleEmitter`s / `Trail`s when prefabs are not yet dropped (zero console warnings).
    - Reads `ClientSettingsStore.get().reducedVfx` and `InputMode.getMode() == "Touch"` to scale `ParticleEmitter` `Rate`, burst counts, `Lifetime`, and active concurrent burst cap via `VfxContractRules`.
    - Enforces active burst cap & per-cue cooldown via `VfxContractRules.shouldThrottleSpawn`, cleans up all spawned VFX automatically (pool return or `task.delay` destroy), and supports `VfxManager.cleanup()`.
    - API: `playAt(vfxName, cframe, options?)`, `setWeaponTrail(character, weaponType, active)`, `attachCageAura(cageModel, gradeId)`, `refreshSettings()`, `cleanup()`.
- `src/ReplicatedStorage/Core/EquipIconUtil.luau`
  - Convenience atlas registry matching `ItemIconUtil.luau` (`AtlasUtil.createRegistry(EquipIconsSlots, EquipIconsPages)`).
- `src/ReplicatedStorage/Core/Atlases/EquipIconsSlots.luau` & `src/ReplicatedStorage/Core/Atlases/EquipIconsPages.luau`
  - Generated via `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -AtlasesOnly`.
- `tests/unit/VfxContractRules.spec.luau`
  - Pure Lune unit tests verifying the 23-entry Zone 1 VFX manifest (zero duplicates), all VFX name resolvers, `Reduced VFX` / Mobile particle scaling and burst caps, throttling logic, `NaN`/`±Inf`/negative sanitization, and `EquipIconUtil` / `EquipIconsSlots` loadability.

### Modify — Server Boot & Client VFX Hooks
- `src/ServerScriptService/Server/ServerBootstrap.server.luau`
  - Ensure `ReplicatedStorage/Assets/VFX` folder hierarchy exists on boot (right after `AnimationDriver.ensureFolder()`) so artists have a guaranteed Studio drop target and clients never wait/warn on missing folders.
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
  - On `CombatHitBroadcast` / dummy hit feedback: invoke `VfxManager.playAt(VfxContractRules.resolveHitVfx(isCrit, isWeakPoint, isPartBreak), ...)` and `VFX_Dummy_HitSpark` for Training Dummy hits.
  - On `HitStart` / `HitEnd` markers (and `stopTrack` / cleanup): toggle `VfxManager.setWeaponTrail(player.Character, weaponType, active)`.
  - On local player CC hit / Launch transition: play `VFX_Player_Hit` / `VFX_Player_LaunchDust` at character root.
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau`
  - On Pen visual tier upgrade (`nextTier > prevTier`): play `VfxManager.playAt("VFX_Facility_Upgrade", plot.model:GetPivot())`.
- `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau`
  - When a Capture Cage hatch/open or `CarryingCage` auto-return completes, trigger `VFX_Cage_Open` / `VFX_CarryCage_AutoReturn` at the player's root position (if available).
  - Forward `ClientSettingsStore` `reducedVfx` changes to `VfxManager.refreshSettings()`.
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau`
  - On floor change (entering a dungeon floor or returning to 1F Lobby), trigger `VFX_Warp_Portal` at the player's root position.

### Modify — 2D Sprite Atlas Pipeline
- `scripts/build_atlases.py`
  - Support optional `"sheets": [ ... ]` list in `atlas-config.json` (while staying 100% backward-compatible with single `"sheet": "..."`), combining sorted IDs across all listed sheets and raising an explicit `ValueError` if any duplicate ID collides across sheets.
- `assets/atlases/atlas-config.json`
  - Add `EquipIcons` (`cellSize: 64`, `grid: 16`, `padding: 2`, `optional: true`, `sheets: ["src/ReplicatedStorage/Shared/Table/WeaponDataSheet.xlsx", "src/ReplicatedStorage/Shared/Table/ArmorPartDataSheet.xlsx", "src/ReplicatedStorage/Shared/Table/AccessoryDataSheet.xlsx"]`, `sourceDir: "assets/atlases/EquipIcons/source"`, `outputDir: "assets/atlases/EquipIcons/pages"`, `slotsLuau: "src/ReplicatedStorage/Core/Atlases/EquipIconsSlots.luau"`, `pagesLuau: "src/ReplicatedStorage/Core/Atlases/EquipIconsPages.luau"`).

### Out of Scope (Do NOT touch)
- Excel sheets (`*.xlsx` / `*.txt`) and Localization CSVs (`WildHunter.csv`).
- Production UI Modal overhauls (`TASK-035`–`TASK-037`) and FTUE onboarding (`TASK-038`).
- Checking binary `.rbxm` VFX models or placeholder `.png` art files into git (keep `EquipIcons` `optional: true` so builds succeed with 0 source PNGs until art PNGs are dropped).

## 3. Reference (KDS Reuse)
- From `docs/kds-index.md`: `D:\KDefenceSimulator\docs\GhostRush-Options-ReducedVFX.ko.md` (concept reference for mobile & Reduced-VFX emitter scaling; keep WildHunter's `VfxContractRules` + `VfxManager` clean and standalone).

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Rules/VfxContractRules.luau`
```luau
--!strict
local VfxContractRules = {}

export type VfxCategory = "CombatHit" | "WeaponTrail" | "Telegraph" | "World"

export type VfxManifestEntry = {
	vfxName: string,
	category: VfxCategory,
	essential: boolean,
	defaultLifetimeSec: number,
	minCooldownSec: number,
}

export type VfxBudget = {
	rateScale: number,
	burstScale: number,
	lifetimeScale: number,
	maxConcurrentBursts: number,
	allowNonEssential: boolean,
}

export type ScaledParticleParams = {
	rate: number,
	burstCount: number,
	lifetimeSec: number,
	enabled: boolean,
}

function VfxContractRules.defaultZone1VfxManifest(): { VfxManifestEntry }
function VfxContractRules.isKnownVfx(vfxName: string): boolean
function VfxContractRules.resolveHitVfx(isCritical: boolean, isWeakPoint: boolean, isPartBreak: boolean): string
function VfxContractRules.resolveWeaponTrailVfx(weaponType: string): string
function VfxContractRules.resolveTelegraphVfx(shape: string): string
function VfxContractRules.resolveCageAuraVfx(gradeId: number): string
function VfxContractRules.computeBudget(reducedVfx: boolean, isMobile: boolean): VfxBudget
function VfxContractRules.scaleParticleParams(
	baseRate: number,
	baseBurstCount: number,
	baseLifetimeSec: number,
	budget: VfxBudget,
	essential: boolean?
): ScaledParticleParams
function VfxContractRules.shouldThrottleSpawn(
	activeCount: number,
	maxActive: number,
	lastSpawnAt: number?,
	now: number,
	minCooldownSec: number
): boolean

return VfxContractRules
```

### 4.2 Canonical Rules
1. **`defaultZone1VfxManifest()`** (23 unique entries, returns fresh table every call):
   - CombatHit (6): `VFX_Hit_Normal`, `VFX_Hit_Crit`, `VFX_Hit_WeakPoint`, `VFX_Boss_PartBreak`, `VFX_Player_Hit`, `VFX_Player_LaunchDust`
   - WeaponTrail (4): `VFX_Weapon_Trail_Greatsword`, `VFX_Weapon_Trail_Hammer`, `VFX_Weapon_Trail_DualBlades`, `VFX_Weapon_Trail_Staff` (`essential = false`)
   - Telegraph (3): `VFX_Telegraph_Circle`, `VFX_Telegraph_Cone`, `VFX_Telegraph_Line` (`essential = true`)
   - World (10): `VFX_Cage_Aura_G1`..`VFX_Cage_Aura_G5`, `VFX_Cage_Open`, `VFX_Facility_Upgrade`, `VFX_Dummy_HitSpark`, `VFX_Warp_Portal`, `VFX_CarryCage_AutoReturn`
2. **Resolvers**:
   - `resolveHitVfx(isCritical, isWeakPoint, isPartBreak)`: priority `isPartBreak -> "VFX_Boss_PartBreak"`, `isWeakPoint -> "VFX_Hit_WeakPoint"`, `isCritical -> "VFX_Hit_Crit"`, else `"VFX_Hit_Normal"`.
   - `resolveWeaponTrailVfx(weaponType)`: known `"Greatsword" | "Hammer" | "DualBlades" | "Staff"` -> `"VFX_Weapon_Trail_" .. weaponType`, fallback `"VFX_Weapon_Trail_Greatsword"`.
   - `resolveTelegraphVfx(shape)`: `"Cone" -> "VFX_Telegraph_Cone"`, `"Line" | "Rect" -> "VFX_Telegraph_Line"`, else `"VFX_Telegraph_Circle"`.
   - `resolveCageAuraVfx(gradeId)`: sanitize finite integer clamped to `[1, 5]` -> `"VFX_Cage_Aura_G" .. grade`.
3. **Budget & Scaling (`computeBudget` / `scaleParticleParams`)**:
   - `reducedVfx == true`: `rateScale = 0.35`, `burstScale = 0.4`, `lifetimeScale = 0.75`, `maxConcurrentBursts = if isMobile then 8 else 10`, `allowNonEssential = false`.
   - `reducedVfx == false and isMobile == true`: `rateScale = 0.7`, `burstScale = 0.7`, `lifetimeScale = 0.9`, `maxConcurrentBursts = 16`, `allowNonEssential = true`.
   - `reducedVfx == false and isMobile == false`: `rateScale = 1.0`, `burstScale = 1.0`, `lifetimeScale = 1.0`, `maxConcurrentBursts = 24`, `allowNonEssential = true`.
   - In `scaleParticleParams`:
     - Sanitize non-finite / negative base values to `0`.
     - If `essential == false and not budget.allowNonEssential`: return `{ rate = 0, burstCount = 0, lifetimeSec = 0, enabled = false }`.
     - Otherwise `rate = math.max(0, baseRate * budget.rateScale)`, `burstCount = if baseBurstCount > 0 then math.max(1, math.floor(baseBurstCount * budget.burstScale + 0.5)) else 0`, `lifetimeSec = math.max(0, baseLifetimeSec * budget.lifetimeScale)`, `enabled = rate > 0 or burstCount > 0`.
4. **`shouldThrottleSpawn(activeCount, maxActive, lastSpawnAt, now, minCooldownSec)`**:
   - Returns `true` (throttle/skip) if `activeCount >= maxActive` or `maxActive <= 0` or any numeric input is non-finite.
   - If `lastSpawnAt ~= nil` and `minCooldownSec > 0` and `(now - lastSpawnAt) < minCooldownSec`: returns `true`.
   - Otherwise returns `false`.

## 5. Edge Cases to Verify (in `tests/unit/VfxContractRules.spec.luau`)
1. **Manifest Integrity**: All 23 VFX entries exist, zero duplicate names, mutating returned array does not affect subsequent calls.
2. **Resolver Priority & Fallbacks**:
   - `resolveHitVfx(true, true, true) == "VFX_Boss_PartBreak"`; `(true, true, false) == "VFX_Hit_WeakPoint"`; `(true, false, false) == "VFX_Hit_Crit"`; `(false, false, false) == "VFX_Hit_Normal"`.
   - `resolveCageAuraVfx` clamps `0`, `-3`, `99`, `NaN`, `math.huge` safely to `G1..G5`.
   - `resolveTelegraphVfx("Rect") == "VFX_Telegraph_Line"` and unknown shapes fall back to `"VFX_Telegraph_Circle"`.
3. **Reduced VFX & Mobile Budgets**:
   - Non-essential VFX (`essential = false`) are disabled (`enabled == false`, `rate == 0`, `burstCount == 0`) when `reducedVfx == true`, while essential VFX (`essential = true`) stay enabled with scaled-down burst count (`>= 1`) and rate.
   - `NaN` / negative base params never produce `NaN` or negative outputs.
4. **Throttling**: Enforces `maxActive` cap, cooldown window, and non-finite guards cleanly.
5. **Atlas Pipeline Verification**: `scripts/sync-content.ps1 -AtlasesOnly` succeeds with `EquipIcons` configured across 3 sheets (`Weapon`, `ArmorPart`, `Accessory`), generating valid `EquipIconsSlots.luau` / `EquipIconsPages.luau` and passing `scripts/verify.ps1`.

## 6. Acceptance Criteria (Automated Tests Only)
- [ ] `VfxContractRules.luau` (`--!strict`, zero Roblox globals) and `tests/unit/VfxContractRules.spec.luau` implemented and passing.
- [ ] `VfxManager.luau` implemented under `Client/Systems/` with `ReplicatedStorage/Assets/VFX/` prefab swap, lightweight whitebox fallbacks, `Reduced VFX` / Mobile scaling, and active burst caps; `ReplicatedStorage/Assets/VFX` ensured in `ServerBootstrap.server.luau`.
- [ ] Combat, Pen, Idle, and Dungeon client controllers hooked cleanly to `VfxManager` with zero regressions.
- [ ] `scripts/build_atlases.py` supports multi-sheet `"sheets"`, `atlas-config.json` includes `EquipIcons`, `scripts/sync-content.ps1 -AtlasesOnly` succeeds, and `EquipIconUtil.luau` is created.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + Excel/Loc/Atlas checks + all Lune tests passing).
