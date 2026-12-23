# TASK-177: Phase 4B End-to-End Wiring — B6F Gorilla (`106`: `P056`/`P048`) & B7F Bull (`107`: `P058`/`P055`), Cover Rocks, Tracking Dumbbells & Weaken Synergy

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity **`Gemini Neon`** *(cross-system server/client sync, cover-rock shadow authority, homing dumbbell physics/weaken wiring, and Excel/CSV content pipeline per `AGENTS.md`)*
- **Depends On**: `TASK-176` (`BossGimmickRules` cover rocks + tracking dumbbells, `BossMultiStageRules` `P056`/`P048`/`P058`/`P055`, `VfxContractRules.bossPatternPhase4BVfxManifest` — `DONE`)
- **Status**: DONE (`verify.ps1` exit 0; 981/981 tests, 105 files; Studio playtest pending)
- **Pillar**: BossAction

## 1. Goal
Complete **Phase 4B** of [BOSS_PATTERN_AND_AGGRO_DESIGN.md](../BOSS_PATTERN_AND_AGGRO_DESIGN.md) end-to-end across tables, localization, server adapter, and client VFX/HUD:
1. Replace `106` (B6F Gorilla: `P065`, `P056`, `P048`) & `107` (B7F Bull: `P065`, `P058`, `P055`) in `BossPatternDataSheet.xlsx` (keeping `100..105` and legacy `108..113` intact), and add EN/KO Phase 4B callout/object keys in `WildHunter.csv` + sync via `scripts/sync-content.ps1`.
2. Wire `P056` 4-direction Cover Rock spawning, cyan shadow guides, server-side `isCoveredByRock` blast protection, and 50% post-wave `GroggyExpose` into `DungeonRuntimeAdapter.luau`.
3. Wire `P058` 3-pillar arena obstacles + homing `TrackingDumbbell` world models, pillar-smash `5.0s` `+20%` boss weaken (`resolveBossWeakenMult`), and `P055` delayed whirlwind spin (`pillarWeakened = true`) into `DungeonRuntimeAdapter.luau`.
4. Wire Phase 4B VFX manifest presets (`VFX_Telegraph_Star`, `VFX_Boss_CoverRock`, `VFX_Boss_TrackingDumbbell`) and HUD callouts (`HIDE BEHIND THE ROCKS!`, `PILLAR SMASH! BOSS WEAKENED!`) into `VfxManager.luau`, `BossTelegraphController.luau`, and `DungeonHudController.client.luau`.

## 2. Scope & Files
### Modify
- `src/ReplicatedStorage/Shared/Table/BossPatternDataSheet.xlsx` *(regenerates `.txt`)*
- `src/localization/WildHunter.csv` *(regenerates `WildHunter.rojo.csv` & `LocalizationKeys.luau`)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/VfxManager.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau`
- Tests: `DungeonTableLoader.spec.luau`, `AnimationContractRules.spec.luau`, `BossPatternStageRules.spec.luau`, `DungeonRuntimeDomain.spec.luau`, `BossClashSim.spec.luau`, `BossPartCombatSim.spec.luau`, `BossTimelines.spec.luau`.

### Out of Scope
- B8F–B13F (`108..113`) legacy pattern rows (`Id = 33..56`) and Phase 2/3/4A rows (`100..105`).
- Phase 4C–4D patterns (`P046`, `P059`, `P044`, `P054`, etc.) or `docs/HANDOFF.md`.

## 3. Acceptance Criteria
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` exits `0`.
- [x] B6F (`106`) runs `P065`/`P056`/`P048`; B7F (`107`) runs `P065`/`P058`/`P055`; B8F–B13F (`108..113`) keep legacy 4-move regression intact.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.
- [ ] **Pending User Studio Check (Phase 4B Gate)**:
  1. B6F Gorilla (`106`): `P056` spawns 4 cover rocks with cyan shadow guides and `바위 뒤로 엄폐하세요!`; hiding behind any rock blocks 100% of the fury blast, and at `<= 50% HP` a `3.0s` `그로기!` window opens after the wave; `P048` emits 2 synchronized purple jump rings cleanly.
  2. B7F Bull (`107`): `P058` spawns 3 pillars and homing dumbbell(s); kiting a dumbbell into a pillar shatters it with `기둥 충돌! 보스 약화!`, boosts damage by `+20%` for `5s`, and delays `P055` whirlwind spin after the 5-ray Star burst.
