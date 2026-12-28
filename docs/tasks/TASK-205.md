# TASK-205: Separate Direct-Hit Interrupts from Ground Hazard DoT (`DamageOnly` Decoupling)

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (1087/1087 tests passing)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Keep attack interruption and knockback on heavy direct boss hits (charges, slams, direct explosions, beams/spins), while converting persistent ground DoT zones (`P045` residual fire pool, `P042` residual poison pool, `P025` `FrostShrinkTick`, and future periodic residual zones) to **damage-only ticks** that reduce HP without interrupting player attacks/charges, causing knockback, or triggering heavy camera shake/hitstop/flinch visuals.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/CombatCcRules.luau` *(add explicit `damageOnly: boolean?` / pure `applyImpact` damage-only branch that respects i-frames & Super-Armor mitigation without altering CC phase or `interruptedAction`)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(decouple `noInterrupt` from `bypassIFrame` in `Present.applyPhase2Hit`; mark `Periodic` residual ticks in `Present.launchHazard` as `damageOnly = true` / `noInterrupt = true` / `hitstopSec = 0` / `cameraShakePreset = "None"`; convert `FrostShrinkTick` from `Knockback(8)/hitstop(0.03)` to `damageOnly = true`)*
- `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau` *(route `noInterrupt` / `damageOnly` cleanly through `CombatCcRules.applyImpact` so Super-Armor damage reduction, i-frame rules, and existing CC state are preserved; emit `damageOnly = true`, `cameraShakePreset = "None"`, `hitstopSec = 0` on CC remote)*
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau` *(when `body.damageOnly == true`, skip `CameraShakeDriver`, skip heavy `PlayerDamaged` / `VFX_Player_Hit` / `forceIdleCombat()`, and render lightweight non-disruptive damage tick feedback)*
- `tests/unit/CombatCcRules.spec.luau` *(add unit coverage for `damageOnly` vs direct hit, i-frame, Super-Armor mitigation, active Knockdown/Getup preservation, simultaneous direct+DoT hit)*

### Out of Scope (Do NOT touch)
- Do NOT change boss pattern selection frequency or HP milestone budgets (`TASK-206`).
- Do NOT change direct hit reactions on `P002`, `P065`, `P066_LeapSlam`, `P015`, `P023`, `P055`, `P035`, `P038`, or the initial direct slam/drop of `P045` / `P042`.
- Do NOT modify `BossPatternDataSheet.xlsx` or `BossPoseRules.luau`.

## 3. Reference
- `docs/COMBAT_IMPROVEMENT_REVIEW.md` (§4 피해와 공격 중단을 분리하는 기준, §6 검토할 코드 위치)
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` (`applyPhase2Hit`, `launchHazard`, `FrostShrinkTick`)

## 4. Specification & Data Contracts
- **Pure `CombatCcRules.luau` Contract**:
  ```luau
  export type ImpactInput = {
      -- existing fields preserved ...
      damageOnly: boolean?, -- true for ground DoT / residual ticks: HP loss only, never interrupts or changes CcState
  }
  ```
  - When `input.damageOnly == true`:
    1. If `input.targetHasIFrame == true or state.hasIFrame == true`: return `evaded = true`, `appliedDamage = 0`, `interruptedAction = false`, unchanged copy of `state`.
    2. If `input.targetHasSuperArmor == true`: apply `rawDamage * clamp(targetSuperArmorDmgMult, 0, 1)` with `resistedBySuperArmor = true`, `interruptedAction = false`, unchanged copy of `state`.
    3. Otherwise: apply full `rawDamage` with `evaded = false`, `resistedBySuperArmor = false`, `interruptedAction = false`, unchanged copy of `state` (`phase`, `elapsedSec`, `durationSec`, `canAct`, `hasIFrame` untouched), `events = { "DamageOnlyTick" }`.
    4. Never enters `Flinch`, `Knockback`, `Launched`, `KnockedDown`, or `Stunned`, even if `impactType` was passed as `"Flinch"` or `"Knockback"`.

- **Server Adapter Contracts**:
  1. **`DungeonRuntimeAdapter.luau` — `Present.applyPhase2Hit`**:
     - **CRITICAL DECOUPLING**: Remove `if impact.noInterrupt == true then bypassIFrame = true end` inside the `damageMode == "MaxHpRatio"` branch. `bypassIFrame` MUST ONLY be set when `impact.bypassIFrame == true` or `damageMode == "LethalCurrentHp"` (keep existing `P028` chain tether / gimmick failure behavior by passing `bypassIFrame = true` explicitly only where intended, never implicitly via `noInterrupt`).
     - Forward `damageOnly = impact.damageOnly == true` (in addition to `noInterrupt = impact.noInterrupt == true`) to `applyBossImpactToPlayer`.
  2. **`DungeonRuntimeAdapter.luau` — `Present.launchHazard`**:
     - Only when `periodic == true` (e.g., `P045` residual fire pool, `P042` residual poison pool): set `damageOnly = true`, `noInterrupt = true`, `knockbackDist = 0`, `downDurationSec = 0`, `hitstopSec = 0`, `cameraShakePreset = "None"`.
     - Preserve the initial `Instant` slam/drop stage (`P045`/`P042` stage 1) with its existing `Knockdown` / `Knockback` interruption.
     - Preserve existing rule that `P045` tutorial first cast spawns no residual hazard.
  3. **`DungeonRuntimeAdapter.luau` — `FrostShrinkTick` (`P025` outer cold)**:
     - Change impact table to `damageOnly = true`, `noInterrupt = true`, `bypassIFrame = false`, `impactType = "Flinch"`, `knockbackDist = 0`, `downDurationSec = 0`, `hitstopSec = 0`, `cameraShakePreset = "None"`.
  4. **`CombatRuntimeAdapter.luau` — `applyBossImpactToPlayer`**:
     - Treat `damageOnly = input.damageOnly == true or input.noInterrupt == true`.
     - When `damageOnly == true`: do NOT skip `CombatCcRules.applyImpact` — call it with `damageOnly = true` so Super-Armor mitigation and i-frames stay consistent, do NOT clear `superArmorByUser` / `iframeByUser`, do NOT mutate `ccByUser[userId]`, and allow ticks to respect existing `KnockedDown`/`Launched` state without resetting getup timers.
     - Fire `ccEvent` with `damageOnly = true`, `interruptedAction = false`, `hitstopSec = 0`, `cameraShakePreset = "None"`.

- **Client Contract (`CombatController.client.luau`)**:
  - In the `ccEvent` handler, check `if body.damageOnly == true then ... return end` **BEFORE** calling `CameraShakeDriver.triggerPreset`, `SoundManager.playCue("PlayerDamaged")`, `VfxManager.playAt("VFX_Player_Hit", ...)`, or `forceIdleCombat()`.
  - For `damageOnly == true` (and `appliedDamage > 0`): do NOT trigger camera shake, hitstop, or player flinch animation; optionally show a small subtle damage feedback popup/number without cancelling active attacks, hold charges, combos, skills, or movement.
  - If a direct hit (`damageOnly ~= true`, `interruptedAction == true`) arrives on the same frame as a DoT tick, the direct hit's normal interrupt/knockback/camera shake still executes once cleanly.

- **Edge Cases**:
  1. NaN/Inf/negative `rawDamage` -> clamped to `0`, no error.
  2. Player already in `KnockedDown` or `Getup` when a `damageOnly` tick fires -> `Getup` i-frames evade it; `KnockedDown` timer & `phase` remain untouched.
  3. Player holding Greatsword `Charge3` or chaining DualBlades combo inside `P042` poison / `P045` fire / `P025` outer frost -> charge/combo continues uninterrupted while HP drops.
  4. Safe-area / purification flower / death / invincibility rules remain 100% intact.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/CombatCcRules.spec.luau` verifies `damageOnly = true` deals HP damage without interrupting, preserves active CC phase/timers, honors `targetHasIFrame` and `targetHasSuperArmor` mitigation, and never changes `canAct` or `animClipName`.
- [x] Direct hits (`damageOnly ~= true`) retain existing Flinch/Knockback/Launch/Knockdown behavior and all existing `BossTimelines` / `BossPhase4A` / `BossPhase5` tests pass.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content check + all `lune` tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-205.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter CombatCc -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-205.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
