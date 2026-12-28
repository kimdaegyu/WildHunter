# TASK-210: 6-Variant Fast-Tempo Boss Basic Attacks (0.5–3.0s) & Hit-Feel Wiring

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon` *(cross-system server/client combat feel, multi-stage combo sequencing, and FSM timing sync)*
- **Status**: DONE (1091/1091 tests passing)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Replace the single slow (`1.95s`), zero-feedback boss `BasicAttack` with 6 fast-tempo (`0.72s–2.75s`) boxing & heavy-slam variants (`Jab`, `RightCross`, `LeftHook`, `OneTwo`, `TwoHandSlam`, `OneTwoSlam`), wiring multi-stage hit timing, escalating hitstop/camera-shake feedback, and dedicated animation clip routing with safe fallbacks.

## 2. Scope & Files
### Modified
- `src/ReplicatedStorage/Shared/Rules/BossMultiStageRules.luau` *(6 `BasicAttackVariant` definitions, `BASIC_ATTACK_ROTATION`, `pickBasicAttackVariant`, `getBasicAttackTiming`, multi-stage `buildBasicAttack` with per-stage `hitstopSec` / `cameraShakePreset`)*
- `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau` *(routed all 6 `BasicAttack_*` variants to `Boss_Common_Basic_*` clips with safe fallbacks to `Boss_Common_Swipe_*` / `Boss_Common_HeavySlam`)*
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` *(rotates 6 `BasicAttack` variants, clones pattern with variant-specific `telegraphSec`/`hitStartSec`/`hitEndSec`/`recoveryEndSec`/`moveDist`, emits `basicAttackVariant`)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(preloads `Boss_Common_Basic_*`, forwards `basicAttackVariant` into `buildCastPlan`, honors per-stage `hitstopSec`/`cameraShakePreset`)*
- `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau` *(preserves `hitstopSec` and `cameraShakePreset` on `damageOnly` hits when `playHitVfx == true`, keeping ground DoT silent)*
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau` *(triggers lightweight camera shake and hitstop on `damageOnly` boss basic hits while keeping `noInterrupt` player action protection)*
- `src/ReplicatedStorage/Shared/Table/BossPatternDataSheet.xlsx` + `.txt` *(tuned `BasicAttack` rows across all 16 bosses: `Weight=75`, faster baseline timings, `HitstopSec=0.03`, `CameraShakePreset=Light`)*
- `src/ReplicatedStorage/Shared/Table/BossAnimationDataSheet.xlsx` + `.txt` *(registered rows `22..27` for `Boss_Common_Basic_*`)*
- `tests/unit/BossMultiStageRules.spec.luau` & `tests/unit/BossPoseRules.spec.luau` *(added 6-variant tempo, combo, impact feel, and clip routing tests)*

## 3. Verification
- `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` -> `CONTENT SYNC OK`
- `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` -> `PASS 1091/1091 tests (115 files, 3573ms)`, `VERIFY OK (stylua + selene + content-check + lune)`
- **Next Handoff**: `docs/tasks/TASK-211.md` (Codex `GPT-6.3 Astra` — author & upload 6 high-impact `Boss_Common_Basic_*` animations + punch/slam VFX polish).
