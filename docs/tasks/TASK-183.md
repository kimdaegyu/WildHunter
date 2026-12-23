# TASK-183: Phase 5 End-to-End Wiring & B14F/B15F Dedicated Boss Registration (`113` Polar Bear, `114` Mammoth, `115` Pomeranian)

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity **`Gemini Neon`** *(cross-system server/client sync, dedicated B14F/B15F boss data registration across 6 Excel sheets + EN/KO localization, Phase 5 gimmick 3D/authority wiring, and prefab-safe fallback per `AGENTS.md`)*
- **Depends On**: `TASK-182` (`DONE`)
- **Status**: DONE (`verify.ps1` exit 0; 1003/1003 tests, 108 files; Studio playtest pending)
- **Pillar**: BossAction

## 1. Goal
Complete **Phase 5 (Final Bosses)** of [BOSS_PATTERN_AND_AGGRO_DESIGN.md](../BOSS_PATTERN_AND_AGGRO_DESIGN.md) end-to-end across gameplay tables, localization, server authority, client VFX/HUD, and prefab safety — bringing all 16 bosses (`Tutorial 100` + `B1F..B15F 101..115`) onto the unified 34-pattern combat architecture:
1. **Dedicated B14F (`114`) & B15F (`115`) Boss Registration (Preserving B1F `101` Regression)**:
   - Register `114` (`Glacier Tusk Mammoth` / `빙하 상아 매머드`, `Stage14/Boss`, `Egg 518`, `Acc 3137..3139`) and `115` (`Royal Fluff Pomeranian` / `왕관 솜털 포메라니안`, `Stage15/Boss`, `Egg 519`, `Acc 3140..3142`) across `MonsterDataSheet.xlsx`, `BossPartDataSheet.xlsx`, `EggDataSheet.xlsx`, `AccessoryDataSheet.xlsx`, `DungeonDataSheet.xlsx`, `PrefabContractRules.luau` (`94` manifest entries), and `WildHunter.csv` (18 new EN/KO keys, 787 total).
   - Add prefab-safe fallback in `DungeonRuntimeAdapter.luau` & `PenWorldController.client.luau` so `Stage14/Boss` and `Stage15/Boss` gracefully fall back to `Stage13/Boss` / `Stage1/Boss` in Studio until `boss14`/`boss15` 3D meshes are imported (auto-switching once imported with zero table/code edits).
   - Replace `113` (B13F Polar Bear) legacy 4-move rows with `P065`, `P022`, `P031`, and register `114` (`P065`, `P006`, `P025` at HP ≤ 20%) and `115` (`P065`, `P061`, `P035` at HP ≤ 30%) in `BossPatternDataSheet.xlsx` (`50` rows total; B1F `101` untouched).
2. **Server Authority & 3D Gimmicks (`DungeonRuntimeAdapter.luau`)**:
   - `P022`: Spawn 3 glowing `BossWarmthBrazier` models (`radius = 12.0`, stud `BillboardGui`), step `BossGimmickRules.stepFrostbite`, apply freeze knockdown at `100` chill, respect `frostPauseUntil`.
   - `P031`: Spawn rotating `BossCrossBoomerang` models (`1` Solo / `2` Party), step `BossGimmickRules.stepCrossBoomerangs`, pause frostbite for `5.0s` + send `"FrostPaused"` on cross/boss shatter.
   - `P006`: Reuse `invulnWindow` (`0.70s` airborne `Invulnerable`), Stage 1 `Blockable` slam → Stage 2 `ExpandingJumpRing` wave.
   - `P025`: Spawn 24-segment shrinking `BossFrostShrinkRing` (`75 → 36` studs over `18s`) + `0.60s` periodic outer frost ticks.
   - `P061`: Spawn orbiting cyan `BossMovingSafeRing` (`radius = 13.0`, `10` studs/s) + `p061CloneCount` (`3` intact / `1` broken `Tail`) translucent clones; protect players inside the moving ring in `damageStage`.
   - `P035`: Fire `"ClimaxStart"` beam/combo warning + existing `Line` → `ExpandingJumpRing` → `3.0s` post-landing `GroggyExpose`.
   - Clean up all Phase 5 state/instances on `cancelPlan` (cast-scoped) and `resetPhase2` (encounter reset/wipe/death).
3. **Client VFX, Telegraphs & HUD (`VfxManager.luau`, `BossTelegraphController.luau`, `DungeonHudController.client.luau`)**:
   - Register `VfxContractRules.bossPatternPhase5VfxManifest()` (4 presets: `VFX_Boss_BrazierWarmth`, `VFX_Boss_FrostShrink`, `VFX_Boss_MovingSafeRing`, `VFX_Boss_ClimaxBeam`).
   - Add `P022/P031/P006/P025/P061/P035` to `HEAVY_PATTERNS` and wire 6 callouts (`BossWarmthBrazier`, `BossCrossBoomerang`, `BossFrostPaused`, `BossArcticShrink`, `BossMovingSafeRing`, `BossClimaxCombo`).

## 2. Scope & Files
### Modify
- `src/ReplicatedStorage/Shared/Table/{MonsterDataSheet,BossPartDataSheet,EggDataSheet,AccessoryDataSheet,DungeonDataSheet,BossPatternDataSheet}.xlsx` *(+ synced `.txt`)*
- `src/localization/WildHunter.csv` *(+ synced `WildHunter.rojo.csv` & `LocalizationKeys.luau`)*
- `src/ReplicatedStorage/Shared/Rules/PrefabContractRules.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/VfxManager.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau`
- Tests: `PrefabContractRules.spec.luau`, `EquipmentTableLoader.spec.luau`, `AnimationContractRules.spec.luau`, `DungeonTableLoader.spec.luau`, `BossPatternStageRules.spec.luau`, `DungeonRuntimeDomain.spec.luau`, `BossClashSim.spec.luau`, `BossPartCombatSim.spec.luau`, `BossTimelines.spec.luau`.

## 3. Acceptance Criteria
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` exits `0`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.
- [ ] **Pending User Studio Check (Phase 5 Final Gate)**:
  1. **B1F Rabbit (`101`) Regression**: Unchanged (`P065`, `P001_RingDonut`, `P001_Cross`), unaffected by B14F/B15F registration.
  2. **B13F Polar Bear (`113`)**: `P022` spawns 3 lit `"온기 화로"` braziers (standing outside builds chill → freeze, inside warms up); `P031` spawns homing boomerangs (Solo: lure into boss body / 2P: cross-collide → `"부메랑 파훼! 한기 축적이 잠시 멈춥니다!"` pauses chill for `5s`).
  3. **B14F Glacier Mammoth (`114`, `1.5x` scale)**: `P006` goes `Invulnerable` for `0.70s` mid-leap, lands with orange `Blockable` slam, then fires violet `ExpandingJumpRing` with clean roll→jump gap; at HP ≤ 20%, `P025` shrinks the cyan frost ring from `75` down to `36` studs with outer freeze ticks.
  4. **B15F Royal Fluff Pomeranian (`115`, `0.85x` scale)**: `P061` spawns orbiting cyan `"이동 안전 원"` (`10` studs/s) + `3` off-beat clone slashes (`1` after `Tail` break); at HP ≤ 30%, `P035` fires locked beam → sequential `ExpandingJumpRing` → `3.0s` post-landing `GroggyExpose` (full Greatsword `Charge3` counter window).
  5. **Encounter Reset / Wipe**: Dying or leaving clears all braziers, boomerangs, frost shrink ring segments, moving safe ring, and clones with `0` leftover parts.
