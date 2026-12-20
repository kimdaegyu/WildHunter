# TASK-131: Wire 9 3-Lane Variants, 3 Arena Shapes, Lighting Tiers & 4 New 3D Env Prefabs into Live Runtime

- **Owner**: Codex or Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Model**: **`Codex GPT-6.3 Astra`** *(1순위 — 대형 `DungeonRuntimeAdapter.luau` 내 3D 공간 좌표·회전·다리/제단/짐랙 배치 및 라이팅 티어 연결에 강하며 `TASK-130`을 1회 통과)*
- **Alternative Model**: **`Cursor Grok 4.7 High`** *(2순위 — 모든 좌표·회전·폴백 계약이 아래에 명시되어 있어 Cursor 표준 모델로도 구현 가능)*
- **Escalation (`Cursor Claude Sonnet 5.5`)**: `Grok 4.7 High` 또는 `Codex`가 검증에 실패할 경우에만 재시도 에스컬레이션
- **Status**: DONE *(Implemented by Codex GPT-6.3 Astra & reviewed — `PASS 755/755 (82 files, 716ms)` / `VERIFY OK`)*
- **Pillar**: HackAndSlash | BossAction | Infra

## 1. Goal (1-2 sentences)
Wire the `TASK-130` floor metadata (`ArenaShape`, `BridgeStyle`, `LightingTier`) and the 4 newly normalized 3D environment prefabs (`Env_Bridge_Zone1_Timber`, `Env_GymRack_Props`, `Env_EliteTotem_Dumbbell`, `Env_BuffShrine_Protein`) into `DungeonRuntimeAdapter.luau`, `EnvironmentRules.luau`, and `EnvironmentController.client.luau` so every B1F–B15F dungeon and the Tutorial arena visibly render distinct 3-lane layouts, `Circle`/`Octagon`/`SquareCourt` boss arenas, tiered biome lighting, wooden bridges, gym racks, and left/right lane shrines.

## 2. Scope & Files
### Modify
- `src/ReplicatedStorage/Shared/Rules/EnvironmentRules.luau`
- `src/ReplicatedStorage/Shared/Rules/LegoTerrainRules.luau` *(add pure placement helpers for Bridge decorations & Arena GymRack spots so geometry stays unit-tested)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/EnvironmentController.client.luau`
- `tests/unit/EnvironmentRules.spec.luau`
- `tests/unit/LegoTerrainRules.spec.luau`

### Out of Scope (Do NOT touch)
- `DungeonDataSheet.xlsx`, `MonsterDataSheet.xlsx`, `DataConfig.luau`, `WildHunter.csv`, `LobbyWhiteboxAdapter.luau`, `CombatController.client.luau`, or `docs/HANDOFF.md`.
- Do NOT bake new `MaterialService` variants in this ticket (`FloorMatVariant` custom textures will be baked in a dedicated Studio art pass; keep existing `WildHunterLegoStuds` / `WildHunterCartoonWater` runtime behavior intact).
- Do NOT modify any boss combat FSM, drop rates, or damage formulas.

## 3. Reference (Optional — KDS Reuse)
- Visual target mockups: `assets/ZoneImage/TutorialZone.png`, `Zone1.png`–`Zone5.png`.
- Normalized 3D prefabs already saved in Studio (`ServerStorage/Prefabs/Environment/`):
  - `Env_Bridge_Zone1_Timber` (`12 × 5.5 × 18` studs, pivot = walk-deck center `Y=0`, travel axis = `Z`)
  - `Env_GymRack_Props` (`10 × 6 × 4.4` studs, pivot = bottom center `Y=0`, front = `-Z`)
  - `Env_EliteTotem_Dumbbell` (`10 × 8.9 × 8.5` studs, pivot = bottom center `Y=0`)
  - `Env_BuffShrine_Protein` (`8.5 × 10.5 × 8.5` studs, pivot = bottom center `Y=0`, glow part `ProteinShrine_07_CyanEnergyGlow` + `PointLight`)

## 4. Specification & Data Contracts

### 4.1 Pure Lighting Tiers (`src/ReplicatedStorage/Shared/Rules/EnvironmentRules.luau`)
Keep 100% pure `--!strict` Luau (zero Roblox globals).

- **Add pure helpers** (keeping 1-argument `getAtmospherePreset(activeFloor)` 100% unchanged for backward compatibility):
  ```luau
  function EnvironmentRules.resolveLightingTier(activeFloor: number?): number
  function EnvironmentRules.applyLightingTier(preset: AtmospherePreset, lightingTier: number?): AtmospherePreset
  ```
- **Exact formulas**:
  1. `resolveLightingTier(activeFloor)`:
     - If `activeFloor == nil`, non-finite, or `activeFloor <= 0` → return `1`.
     - Otherwise `local f = math.floor(activeFloor); return ((f - 1) % 3) + 1` *(matches `DungeonDataSheet.LightingTier`: floors `1,4,7,10,13 -> 1`, `2,5,8,11,14 -> 2`, `3,6,9,12,15 -> 3`)*.
  2. `applyLightingTier(preset, lightingTier)`:
     - Returns a **fresh defensive copy** (never mutates input `preset`).
     - Clamp `tier = math.clamp(math.floor(finiteOr(lightingTier, 1)), 1, 3)`.
     - `tier == 1`: identical copy of `preset`.
     - `tier == 2` (mid-tier golden/misty depth):
       - `clockTime = math.clamp(preset.clockTime + 1.1, 6, 22)`
       - `brightness = math.max(0.8, preset.brightness * 0.92)`
       - `density = math.clamp(preset.density + 0.04, 0, 0.75)`
       - `haze = math.clamp(preset.haze + 0.2, 0, 4)`
     - `tier == 3` (deep-tier dramatic dusk/abyss):
       - `clockTime = math.clamp(preset.clockTime + 2.0, 6, 22)`
       - `brightness = math.max(0.7, preset.brightness * 0.84)`
       - `density = math.clamp(preset.density + 0.08, 0, 0.75)`
       - `haze = math.clamp(preset.haze + 0.4, 0, 4)`
       - `glare = math.clamp(preset.glare + 0.1, 0, 1)`

### 4.2 Pure Bridge & Arena Prop Placement Helpers (`src/ReplicatedStorage/Shared/Rules/LegoTerrainRules.luau`)
Keep 100% pure `--!strict` Luau (zero Roblox globals).

- **New Types & Pure Functions**:
  ```luau
  export type BridgeDecorPlacement = {
  	x: number,
  	y: number,
  	z: number,
  	yawRad: number,
  	scale: number,
  }

  export type ArenaDecorPlacement = {
  	kind: "GymRack",
  	x: number,
  	y: number,
  	z: number,
  	yawRad: number,
  }

  function LegoTerrainRules.computeBridgeDecorPlacements(map: DungeonWalkableMap): { BridgeDecorPlacement }
  function LegoTerrainRules.computeArenaGymRackPlacements(layout: DungeonLayoutRules.FloorLayout): { ArenaDecorPlacement }
  ```
- **`computeBridgeDecorPlacements(map)`**:
  - Iterate `block` in `map.rects` where `block.kind == "Bridge"`.
  - Determine travel direction:
    - If `string.find(block.id, "WestBridge", 1, true) ~= nil` or `string.find(block.id, "EastBridge", 1, true) ~= nil` (or `spanX > spanZ`): travel is along `X` (`yawRad = math.pi * 0.5`, `travelLen = spanX`, `crossLen = spanZ`).
    - Otherwise: travel is along `Z` (`yawRad = 0`, `travelLen = spanZ`, `crossLen = spanX`).
  - Native `Env_Bridge_Zone1_Timber` is `12` wide × `18` long. Choose uniform `scale = math.clamp(crossLen / 16, 1.0, 1.5)` (capped so posts stay chunky and neat) and `tileLen = 18 * scale`.
  - Emit `count = math.max(1, math.floor(travelLen / tileLen + 0.5))` evenly centered tiles along the travel axis at `y = map.originY + 0.04` (flush above the flat bridge `AccentPath` deck at `originY - 0.04`, zero Z-fighting!).
- **`computeArenaGymRackPlacements(layout)`**:
  - Place 2 decorative `GymRack` spots symmetrically inside the northern half of the Boss Arena, well clear of South/West/East doorways and `bossSpawn`:
    - `r = math.max(12, layout.bossArenaRadius - 12)`
    - Place at angles `-math.pi * 0.28` (NE) and `-math.pi * 0.72` (NW) relative to `bossArenaCenter` (`x = cx + cos(a)*r`, `z = cz + sin(a)*r`, `y = layout.originY`), with `yawRad` facing inward toward `bossArenaCenter`.
    - Works cleanly for both `500`-stud dungeons (`r ≈ 63`) and `200`-stud Tutorial arena (`r ≈ 38..48`).

### 4.3 Live Runtime Wiring (`src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`)
1. **Pass `arenaShape` into `computeFloorLayout`** (around line 469):
   ```luau
   return DungeonLayoutRules.computeFloorLayout(runtime.floor, runtime.originY, data.dungeonSizeStuds, {
   	bossArenaDiameter = floorCfg.bossArenaDiameter,
   	portalToBossDist = floorCfg.portalToBossDist,
   	arenaShape = floorCfg.arenaShape,
   })
   ```
2. **Fix `buildBarrier` Wall Orientation for `Octagon` & `SquareCourt`** (around line 1455 — **CRITICAL**):
   - Replace `CFrame.lookAt(segment.center, center)` (which rotates split polygon wall halves crookedly!) with outward-normal alignment using `segment.angleRad`:
     ```luau
     local outward = Vector3.new(math.cos(segment.angleRad), 0, math.sin(segment.angleRad))
     local pos = Vector3.new(segment.center.x, segment.center.y, segment.center.z)
     local placed = CFrame.lookAt(pos, pos - outward)
     ```
   - *(For `"Circle"`, `pos - outward` points identically toward `center`; for `"Octagon"` and `"SquareCourt"`, every straight wall & split doorway edge stays 100% aligned to its polygon face!)*
3. **Shape-Aware `BossArenaPlate` Floor in `Present.buildLegoIsland`** (around line 1915):
   - Read `local shape = layout.bossArenaShape or "Circle"`.
   - `"Circle"`: keep existing `makeDisc(...)` (`Top Y = accent.topY`).
   - `"SquareCourt"`: build 1 flat square `Part` (`size = Vector3.new(r * 2, accent.thickness, r * 2)`) at `(cx, accent.centerY, cz)` with `Present.tileFace(arena, Enum.NormalId.Top, palette.studs)`.
   - `"Octagon"`: build 4 symmetrical slabs of size `Vector3.new(r * 2, accent.thickness, 2 * r * (math.sqrt(2) - 1))` rotated at `yaw = 0`, `math.pi * 0.25`, `math.pi * 0.5`, `math.pi * 0.75`, centered at `(cx, accent.centerY - (i - 1) * 0.008, cz)` (`0.008`-stud micro-step prevents Z-fighting while staying flat and mathematically exact to the regular octagon apothem `r`!), each with `CanCollide = true, CanQuery = true` and `Present.tileFace(..., Enum.NormalId.Top, palette.studs)`.
4. **Mount `Env_Bridge_Zone1_Timber` along Bridge Rects in `Present.buildLegoIsland`**:
   - Keep the underlying flat `Bridge` collider `plate` (`CanCollide = true, CanQuery = true`) intact so players never walk on air or get snagged.
   - For each spot in `LegoTerrainRules.computeBridgeDecorPlacements(map)`:
     - Resolve prefab name: try `"Env_Bridge_" .. bridgeStyle` first (for future Zone 2–5 bridges), fallback to `"Env_Bridge_Zone1_Timber"`.
     - Call `Present.placeEnvironment(model, prefabName, CFrame.new(spot.x, spot.y, spot.z) * CFrame.Angles(0, spot.yawRad, 0), palette, spot.scale)`.
   - *(Note: `Env_Bridge_Zone1_Timber` meshes have `MountainPartKind == nil`, so `Present.placeEnvironment` preserves all 12 normalized colors without re-tinting!)*
5. **Mount `Env_GymRack_Props` in Tutorial & Dungeons**:
   - In both `Present.buildLegoIsland` and `Present.buildTutorialLegoMap`: iterate `LegoTerrainRules.computeArenaGymRackPlacements(layout)` and place `"Env_GymRack_Props"` at `(spot.x, spot.y, spot.z)` rotated by `spot.yawRad`.
6. **Mount `Env_EliteTotem_Dumbbell` at Left-Lane Elite Zone**:
   - In `buildZoneLandmarks(visual)`: place `"Env_EliteTotem_Dumbbell"` in `visual.model` (or `scenery`) at `layout.leftElitePos` (`CFrame.new(pos.x, deckY, pos.z)`), gracefully no-oping if the prefab is absent.
7. **Mount `Env_BuffShrine_Protein` in `Present.buildBuffShrine(visual)`** (around line 2556):
   - Try cloning `ServerStorage.Prefabs.Environment.Env_BuffShrine_Protein` FIRST; if absent, fall back to existing `PrefabRegistry.clone("Prop_DungeonBuffShrine", "Landmark")` → existing whitebox pedestal + orb!
   - When using `Env_BuffShrine_Protein`:
     - Pivot to `CFrame.new(pos.x, deckY, pos.z)`.
     - Set `crystal` to `shrineModel:FindFirstChild("ProteinShrine_07_CyanEnergyGlow", true)` (falling back to first `BasePart`), and `shrineLight` to its `PointLight` (or any descendant `PointLight`).
     - Keep `ProximityPrompt`, `ShrineName` stud billboard, and consumed dimming/light-off behavior (`Present.onShrineTriggered`) 100% intact.

### 4.4 Client Tiered Lighting (`src/StarterPlayer/StarterPlayerScripts/Client/EnvironmentController.client.luau`)
- Replace `currentBiomeId` deduplication with a key combining biome + tier (`local currentPresetKey: string? = nil`, e.g., `preset.biomeId .. ":" .. tostring(tier)`).
- Inside `applyPreset(activeFloor: number?, animate: boolean)`:
  ```luau
  local tier = EnvironmentRules.resolveLightingTier(activeFloor)
  local preset = EnvironmentRules.applyLightingTier(EnvironmentRules.getAtmospherePreset(activeFloor), tier)
  ```
- Keep all TweenService transitions, `Reduced VFX` handling (`sunRays`/`bloom`), `WildHunterEnvironment` vertical scenery hiding, and connection cleanup intact.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/EnvironmentRules.spec.luau`: verifies `resolveLightingTier` (`nil`/`0`/`-1`/`NaN` -> `1`, B1–B15 cycle `1,2,3`), `applyLightingTier` (`tier 1` unchanged, `tier 2/3` progressive clock/brightness/density/haze shifts, defensive copy isolation, `NaN`/out-of-range clamp), and all existing `getAtmospherePreset` assertions stay green.
- [ ] `tests/unit/LegoTerrainRules.spec.luau`: verifies `computeBridgeDecorPlacements` produces valid finite placements for all 9 `LayoutVariantId`s (`y == originY + 0.04`, `scale ∈ [1.0, 1.5]`, `yawRad` aligned with bridge travel axis) and `computeArenaGymRackPlacements` returns 2 inward-facing spots inside both 500-stud dungeon and 200-stud tutorial arenas without overlapping South/West/East doorways.
- [ ] Zero Roblox engine globals inside `EnvironmentRules.luau` and `LegoTerrainRules.luau`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` 0 warnings + content-check + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Codex GPT-6.3 Astra`** *(1순위 추천; 또는 **`Cursor Grok 4.7 High`** 에서도 실행 가능)*
```text
Read docs/tasks/TASK-131.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md.
Pay special attention to the `buildBarrier` outward-normal orientation fix for Octagon/SquareCourt walls and keeping 1-arg `EnvironmentRules.getAtmospherePreset` backward-compatible.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter EnvironmentRules -SkipContentCheck` and `-Filter LegoTerrainRules -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0. Report changed files and test summary concisely.
```
