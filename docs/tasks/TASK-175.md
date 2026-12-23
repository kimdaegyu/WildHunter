# TASK-175: Phase 4A End-to-End Wiring — B4F Boar (`104`: `P023`/`P030`) & B5F Crocodile (`105`: `P042`/`P051`), Cleanse Flower, Rotating Breath & Groggy VFX

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity **`Gemini Neon`** *(cross-system server/client sync, gimmick combat authority, rotating beam & safe-zone VFX, and Excel/CSV content pipeline per `AGENTS.md`)*
- **Depends On**: `TASK-174` (`BossGimmickRules.luau`, `BossHazardRules` rotating cone, `BossMultiStageRules` `P023`/`P030`/`P042`/`P051`, `VfxContractRules.bossPatternPhase4AVfxManifest` — `DONE`)
- **Status**: DONE (`verify.ps1` exit 0; 968/968 tests, 104 files; Studio playtest pending)
- **Pillar**: BossAction

## 1. Goal
Complete **Phase 4A** of [BOSS_PATTERN_AND_AGGRO_DESIGN.md](../BOSS_PATTERN_AND_AGGRO_DESIGN.md) end-to-end across tables, localization, server adapters, and client VFX/HUD:
1. Add `BossLaserBeam` (`47`) and `BossGroggyBreak` (`48`) to `SoundDataSheet.xlsx`, replace `104` (B4F Boar: `P065`, `P023`, `P030`) & `105` (B5F Crocodile: `P065`, `P042`, `P051`) in `BossPatternDataSheet.xlsx` (keeping `100..103` and legacy `106..113` intact), and add EN/KO callout/gimmick keys in `WildHunter.csv` + sync via `scripts/sync-content.ps1`.
2. Wire `BossGimmickRules`, `P023` clamped charge + 360° rotating breath hazard, `P030` charge-phase groggy break (cancels remaining blast + opens single `3.0s` `GroggyExpose`), `P042` max-2 sub-target toxic puddles, and `P051` attackable/interactable Cleanse Flower spawning `SafeArea` (`groupId = "P042_Poison"`) into `DungeonRuntimeAdapter.luau`.
3. Upgrade `VfxManager.luau`, `BossTelegraphController.luau`, and `DungeonHudController.client.luau` with Phase 4A VFX presets, 60FPS rotating 360° cone breath rendering (`BossLaserBeam` + inner safe-band ring), `GroggyBreak` & `CleanseReady` callouts/SFX, and `SafeArea` cleanse visuals.

## 2. Scope & Files
### Modify
- `src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx` *(regenerates `.txt`)*
- `src/ReplicatedStorage/Shared/Table/BossPatternDataSheet.xlsx` *(regenerates `.txt`)*
- `src/localization/WildHunter.csv` *(regenerates `WildHunter.rojo.csv` & `LocalizationKeys.luau`)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/VfxManager.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau`
- Tests: `SoundTableLoader.spec.luau`, `DungeonTableLoader.spec.luau`, `AnimationContractRules.spec.luau`, `BossPatternStageRules.spec.luau`, `DungeonRuntimeDomain.spec.luau`, `BossClashSim.spec.luau`, `BossPartCombatSim.spec.luau`, `BossTimelines.spec.luau`.

### Out of Scope
- B6F–B13F (`106..113`) legacy pattern rows (`Id = 25..56`) and Phase 2/3 rows (`100..103`).
- Phase 4B–4D patterns (`P056`, `P048`, `P058`, `P055`, etc.) or `docs/HANDOFF.md`.

## 3. Acceptance Criteria
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` exits `0`.
- [x] B4F (`104`) runs `P065`/`P023`/`P030`; B5F (`105`) runs `P065`/`P042`/`P051`; B6F–B13F (`106..113`) keep legacy 4-move regression intact.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.
- [ ] **Pending User Studio Check (Phase 4A Gate)**:
  1. B4F Boar (`104`): `P023` orange `Blockable` short charge lands away from wall → 360° rotating crimson breath sweeps smoothly with `BossLaserBeam` + inner safe-band ring (walkable without getting hit); `P030` 6-slice pizza leaves Head & Tail safe slices, and dealing enough damage during charge triggers `그로기 파훼! 지금 극딜!` + cancels the blast + opens `3.0s` `그로기!` counter window.
  2. B5F Crocodile (`105`): `P042` drops `12s` residual poison puddles (1 in Solo, up to 2 in Party); `P051` spawns glowing `해독 꽃` away from boss/poison; attacking or interacting with the flower opens a cyan `정화 장판` that blocks poison damage, followed by 4 clockwise slashes.
