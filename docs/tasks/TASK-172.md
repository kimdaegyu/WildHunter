# TASK-172: Phase 3B — B2F Fox (`102`) & B3F Wolf (`103`) Pattern Sheets, Phase 3 SFX/Loc, Live Aggro/`Approach` Domain & Adapter Wiring, & Client Target HUD/VFX

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity **`Gemini Neon`** *(cross-system server/client sync, live aggro authority, Approach locomotion, multi-stage P002/P015/P036/P047 wiring, and Excel/CSV content pipeline integration per `AGENTS.md`)*
- **Depends On**: `TASK-171` (`BossAggroRules.luau`, `BossCombatFSM` Approach + strict `choosePattern`, `BossMultiStageRules` `P002`/`P015`/`P036`/`P047`, `VfxContractRules.bossPatternPhase3VfxManifest` — `DONE`)
- **Status**: DONE (`verify.ps1` exit 0; 948/948 tests, 102 files; Studio playtest pending)
- **Pillar**: BossAction

## 1. Goal
Complete **Phase 3** of [BOSS_PATTERN_AND_AGGRO_DESIGN.md](../BOSS_PATTERN_AND_AGGRO_DESIGN.md) end-to-end across tables, localization, server domain/adapters, and client rendering/HUD:
1. Add the 3 Phase 3 SFX rows (`BossStepHeavy`, `BossAggroSwitch`, `BossEyeLock`) to `SoundDataSheet.xlsx`, replace `102` (B2F Fox: `P065`, `P002`, `P015`) & `103` (B3F Wolf: `P065`, `P036`, `P047`) with `TargetRule` in `BossPatternDataSheet.xlsx` (keeping `100`, `101`, and `104..113` intact), and add EN/KO target/chase/groggy localization keys in `WildHunter.csv` + sync via `scripts/sync-content.ps1`.
2. Wire `BossAggroRules`, `Approach` phase transitions, strict `choosePattern` pre-validation, pre-lock target-loss cancel, and `P047` HP-threshold queuing (`70% -> 1 wave`, `35% -> 3 waves`) into `DungeonRuntimeDomain.luau` + `DungeonTableLoader.luau` + `BossPoseRules.luau`.
3. Wire live `weaponType` / `isMaxChargeOrSpecial` threat forwarding, live `Approach` movement & step cues, structured Phase 3 cast plans (`P002`, `P015` 2->5 bursts & per-burst dedupe, `P036` 1/2/3 sequence, `P047` post-landing `GroggyExpose`), and boss HUD target sync into `CombatRuntimeAdapter.luau` and `DungeonRuntimeAdapter.luau`.
4. Wire Phase 3 client visuals/audio/HUD: `VfxManager.luau` Phase 3 manifest presets (`VFX_Boss_AggroMark`, `VFX_Boss_EyeLockTether`, `VFX_Boss_ApproachDust`), `BossTelegraphController.luau` (`1/2/3` world-scale sequence markers, `EyeLock` tether & 2D cue, `ApproachStep` dust/SFX), and `DungeonHudController.client.luau` (`[TARGET]` badge, `CHASING` / `GROGGY!` phase presentation, local `BossAggroSwitch` cue + `VFX_Boss_AggroMark`).

## 2. Scope & Files
### Create / Modify
- **Modify** `src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx` *(regenerates `SoundDataSheet.txt`)*
- **Modify** `src/ReplicatedStorage/Shared/Table/BossPatternDataSheet.xlsx` *(regenerates `BossPatternDataSheet.txt`)*
- **Modify** `src/localization/WildHunter.csv` *(regenerates `WildHunter.rojo.csv` & `LocalizationKeys.luau`)*
- **Modify** `src/ReplicatedStorage/Shared/Rules/BossCombatFSM.luau` — optional `targetRule` field on `BossPatternConfig`.
- **Modify** `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau` — `Approach` chase pose branch.
- **Modify** `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau` — parse optional `TargetRule` column.
- **Modify** `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` — `BossAggroRules` integration, `MainTarget` vs `PatternTarget`, `Approach` enter/exit/timeout re-eval, strict `choosePattern`, pre-lock target loss cancel, and `P047` HP threshold triggers.
- **Modify** `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau` — pass `weaponType` & `isMaxChargeOrSpecial` to `applyPlayerBossHit`.
- **Modify** `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` — forward threat metadata, use `isStructuredPattern`, support `P002`/`P015`/`P036`/`P047` plans + per-burst dedupe + `P047` post-landing `GroggyExpose`, live `Approach` movement & step cues, and boss HUD `mainTargetUserId`/`mainTargetName`/`damageState`.
- **Modify** `src/StarterPlayer/StarterPlayerScripts/Client/Systems/VfxManager.luau` — register `bossPatternPhase3VfxManifest()` & whitebox presets.
- **Modify** `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau` — `P002`/`P015`/`P036`/`P047` heavy hums, `1/2/3` sequence badges, `EyeLock` tether & 2D cue, `ApproachStep` dust & `BossStepHeavy`.
- **Modify** `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau` — `[TARGET]` badge, `Approach`/`GroggyExpose` phase labels, `BossAggroSwitch` cue + `VFX_Boss_AggroMark`.
- **Modify Tests**:
  - `tests/unit/SoundTableLoader.spec.luau`
  - `tests/unit/DungeonTableLoader.spec.luau`
  - `tests/unit/DungeonRuntimeDomain.spec.luau`
  - `tests/unit/AnimationContractRules.spec.luau`
  - `tests/sim/BossClashSim.spec.luau`
  - `tests/sim/BossPartCombatSim.spec.luau`
  - `tests/sim/BossTimelines.spec.luau`

### Out of Scope (Do NOT touch)
- B4F–B13F (`MonsterId = 104..113`) legacy pattern rows (`Id = 17..56` in `BossPatternDataSheet.xlsx`).
- Tutorial (`100`) and B1F (`101`) Phase 2 pattern rows.
- `MonsterDataSheet.xlsx` (`114`/`115` registration) or `BossPartDataSheet.xlsx`.
- `VfxContractRules.defaultZone1VfxManifest()` (28) and `bossPatternPhase2VfxManifest()` (6).
- Studio 3D prefabs / animation asset uploads / `docs/HANDOFF.md`.

## 3. Acceptance Criteria
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` exits `0`.
- [x] `BossAggroRules` & `Approach` & strict `choosePattern` run live in `DungeonRuntimeDomain` with unit tests covering 12s decay, 3s lock/hysteresis, `Approach` enter/exit/timeout re-eval, `MainTarget` vs `PatternTarget`, pre-lock target loss cancel, and `P047` 70%/35% thresholds.
- [x] B2F (`102`) runs `P065`/`P002`/`P015`; B3F (`103`) runs `P065`/`P036`/`P047`; B4F–B13F (`104..113`) keep legacy 4-move regression intact.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.
- [ ] **Pending User Studio Check (Phase 3 Gate)**:
  1. B2F Fox (`102`, 2–4P or Solo): verify `Approach` chase when far (no whiffing), `BossStepHeavy` + dust, HUD `[TARGET]` badge & `BossAggroSwitch`, `P002` Eye-Lock tether + 2D `BossEyeLock` on farthest target without changing `MainTarget`, and `P015` 2-burst first cast -> 5-burst normal cast tracking circles with clean escape.
  2. B3F Wolf (`103`): verify `P036` numbered `1 -> 2 -> 3` non-overlapping circles (safe to walk into cleared #1), and `P047` 70% (1 jump wave) / 35% (3 jump waves) followed by post-landing `GROGGY!` window allowing Greatsword `Charge3`.

## 4. Handoff Prompt
> Implemented directly by **Antigravity (`Gemini Neon`)** per `AGENTS.md` (complex cross-system server/client sync & combat authority).
