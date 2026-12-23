# TASK-179: Phase 4C End-to-End Wiring — B8F Tiger (`108`: `P046`/`P059`) & B9F Lion (`109`: `P044`/`P054`), Reflect/Invuln State Sync, Stone Prison Weak-Wall & Clone Snipe

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity **`Gemini Neon`** *(cross-system server/client sync, Reflect/Invulnerable damage-state authority, Stone Prison weak-wall combat/cancel/head-bow wiring, and Excel/CSV content pipeline per `AGENTS.md`)*
- **Depends On**: `TASK-178` (`BossGimmickRules` downtime guard + stone prison + snipe exclusion, `BossMultiStageRules` `P046`/`P059`/`P044`/`P054`, `VfxContractRules.bossPatternPhase4CVfxManifest` — `DONE`)
- **Status**: DONE (`verify.ps1` exit 0; 991/991 tests, 106 files; Studio playtest pending)
- **Pillar**: BossAction

## 1. Goal
Complete **Phase 4C** of [BOSS_PATTERN_AND_AGGRO_DESIGN.md](../BOSS_PATTERN_AND_AGGRO_DESIGN.md) end-to-end across tables, localization, domain, server adapter, and client VFX/HUD:
1. Replace `108` (B8F Tiger: `P065`, `P046`, `P059`) & `109` (B9F Lion: `P065`, `P044`, `P054`) in `BossPatternDataSheet.xlsx` (keeping `100..107` and legacy `110..113` intact), and add EN/KO Phase 4C callout/object keys (`Boss.Callout.ReflectShield`, `Boss.Callout.PrisonTrap`, `Boss.Callout.CloneSnipe`, `Boss.Gimmick.PrisonWeakWall`) in `WildHunter.csv` + sync via `scripts/sync-content.ps1`.
2. Enforce `BossGimmickRules.isBackToBackDowntimeBlocked` in `DungeonRuntimeDomain.luau` (`validateCandidate`) so `P046 -> P059` (and `P034 -> P014`) consecutive downtime windows are blocked authoritatively on the server.
3. Wire `P046` `4.0s` `Reflect` window (`damageStateOverride = "Reflect"` + `reflectStartedAt`), `P059` `0.80s` airborne `Invulnerable` window, `P044` lateral `cloneOrigin` aiming + trapped-target snipe exclusion (`filterEligibleSnipeTargets`), and `P054` Stone Prison 3D ring + glowing Weak Wall (`BillboardGui` HP bar, `ProximityPrompt`, weapon cleave hit, detonation cancel + `2.6s` `GroggyExpose` counter window) into `DungeonRuntimeAdapter.luau`.
4. Wire Phase 4C VFX manifest presets (`VFX_Boss_StateReflect`, `VFX_Boss_StateInvuln`, `VFX_Boss_PrisonWall`, `VFX_Boss_CloneStrike`) and HUD callouts into `VfxManager.luau`, `BossTelegraphController.luau`, and `DungeonHudController.client.luau`.

## 2. Scope & Files
### Modify
- `src/ReplicatedStorage/Shared/Table/BossPatternDataSheet.xlsx` *(regenerates `.txt`)*
- `src/localization/WildHunter.csv` *(regenerates `WildHunter.rojo.csv` & `LocalizationKeys.luau`)*
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/VfxManager.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau`
- Tests: `DungeonTableLoader.spec.luau`, `AnimationContractRules.spec.luau`, `BossPatternStageRules.spec.luau`, `DungeonRuntimeDomain.spec.luau`, `BossClashSim.spec.luau`, `BossPartCombatSim.spec.luau`, `BossTimelines.spec.luau`.

### Out of Scope
- B10F–B13F (`110..113`) legacy pattern rows (`Id = 41..56`) and Phase 2/3/4A/4B rows (`100..107`).
- Phase 4D patterns (`P062`, `P038`, `P028`, `P032`, `P034`, `P008`, `P014`) or `docs/HANDOFF.md`.

## 3. Acceptance Criteria
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` exits `0`.
- [x] B8F (`108`) runs `P065`/`P046`/`P059`; B9F (`109`) runs `P065`/`P044`/`P054`; B10F–B13F (`110..113`) keep legacy 4-move regression intact.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.
- [ ] **Pending User Studio Check (Phase 4C Gate)**:
  1. B8F Tiger (`108`): `P046` raises white reflect shield VFX + `반사 보호막! 공격을 멈추세요!` for `4.0s` (reflects new swings once per `attackSerial`, never immediately followed by `P059`); `P059` turns `Invulnerable` only during the `0.80s` leap and executes inner circle → outer donut → staggered 3rd slam.
  2. B9F Lion (`109`): `P044` fires flank clone snipe (`분신 저격! 측면을 주시하세요!`) from lateral `cloneOrigin` and excludes imprisoned players; `P054` traps target in a stone ring (`기암 감옥! 빛나는 약점 벽을 부수세요!`) with a glowing cyan Weak Wall toward arena center—breaking the wall cancels the blast and opens a `2.6s` `그로기 파훼! 지금 극딜!` counter window.
