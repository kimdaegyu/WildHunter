# TASK-252: Boss Action Core Overhaul (Option C Playback, Clip Timing SSOT, Active-Window Marker Sync, N08/N05/N04 & Boss2 P002 Exhaustion)

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon` *(cross-system server/client combat timing sync, animation-hitbox authority, and Boss2/N08/N05/N04 fixes)*
- **Fallback Escalation**: N/A
- **Status**: DONE (verify.ps1 exit 0; 1189/1189 tests, 125 files)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Eliminate boss slow-motion animation stretching and animation-to-hit desync using **Option C** (decoupled attack/recovery playback with a `7:23`-style Anticipation → Explosive Snap → Clean Follow-through speed curve, measured Studio clip timing SSOT, and active-window marker-synced hit detection for `N01`–`N10`), while fixing `N08` Flying Kick zero-damage reach, `N05` Crescent Kick early hit, `N04` 2-hit swipe alternation, and Boss2 `P002` post-charge `Exhausted_Tired` + `GroggyExpose` punish window.

## 2. Scope & Files
### Create / Modify
- `scripts/studio/export_boss_clip_timings.luau` *(read-only Studio utility to dump measured `Length` and `KeyframeMarker`s from `ReplicatedStorage.Animations.Boss`)*
- `src/ReplicatedStorage/Shared/Config/BossClipTimingConfig.luau` *(pure-data SSOT of measured Studio clip lengths & `HitStart`/`HitEnd` markers)*
- `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau` *(Option C `computeBossAttackPlaybackSpeed`, `102/P002` 3-stage charge + exhaustion routing, `N04` stage 1 Left → stage 2 Right routing)*
- `src/ReplicatedStorage/Shared/Rules/BossMultiStageRules.luau` *(`buildP002` `GroggyExpose` + `exhaustedStartServerTime`/`exhaustedDurationSec`, `buildN05` `0.90s..1.15s` crescent kick sync, `buildN08` `34`-stud flying kick reach covering `-16` backstep + `0..18` trigger range)*
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` *(sync `N05` and `N08` FSM timings & `moveDist2 = 34` / tail-broken `24`)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(remove `recoveryEndSec` slow-motion stretching, drive live Option C speed curve, blend finished one-shots in `Recovery` to `Idle`/`Exhausted_Tired`, extend marker-first active-window sweep + per-stage user dedupe to `N01`–`N06`/`N08`, wire `exhaustedStartAt` → `GroggyExpose` + `BossExhaustedPant`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/BossCombatOverlay.luau` *(show green `EXHAUSTED!` badge + bar on `BossExhaustedPant` as well as `BossReflectBreak`)*
- `tests/unit/BossMultiStageRules.spec.luau` & `tests/unit/BossPoseRules.spec.luau` *(unit tests for Option C speed curve, `102/P002` 3-stage exhaustion, `N04` alternation, `N05` timing, `N08` reach)*

### Out of Scope (Do NOT touch)
- Do NOT touch 3D VFX/trail/eruption visuals in `BossTelegraphController.luau` (belongs to `TASK-253` / Codex `GPT-6.3 Astra`).
- Do NOT modify `BossPatternDataSheet.xlsx` or `Boss.model.json`.

## 3. Acceptance Criteria
- [x] Real Studio clip durations & `HitStart`/`HitEnd` markers measured and mirrored into `BossClipTimingConfig.luau`.
- [x] Unit tests cover `computeBossAttackPlaybackSpeed`, `102/P002` 3-stage + exhaustion, `N04` 2-hit clips, `N05` crescent kick timing, and `N08` flying kick reach.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.
