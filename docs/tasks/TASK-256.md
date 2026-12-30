# TASK-256: B6-B8 Small/Medium/Large Burst Windows, Signature Gimmick Fixes (P056/P058/P046), and Timeout Banner Retention

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (Boss 266/266, full verification 1216/1216 across 125 files, exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Fix the broken signature gimmicks and frustration bottlenecks observed in B6–B8 combat (`P056` missing groggy, `P058` instant melee dumbbell hit without telegraph, `P046` low-reward reflect & `N08` excessive launch knockback, disappearing B8 timeout notice) while establishing a distinct **Small / Medium / Large** burst-window rhythm tailored to each boss.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossGimmickRules.luau` *(P056 always-on `5.5s` groggy; P058 `1.5s` overhead arming grace + spawn behind/above boss + `6.0s` pillar-crash knockdown + `1.5x` weaken; P046 `3.0s` reflect + `0.7s` crack warning -> `4.5s` `GroggyExpose`)*
- `src/ReplicatedStorage/Shared/Rules/BossMultiStageRules.luau` *(wire P056 guaranteed groggy, P058 arming delay & spawn offset, P046 `3.0s` reflect -> `4.5s` `GroggyExpose`, soften `N08` impact from `Launch(24)` to `Knockback(10)` and expand B6–B8 Small/Medium/Large recovery windows)*
- `src/ReplicatedStorage/Shared/Rules/BossNeutralHabitRules.luau` *(B7 Bull: enable close/mid-range `N06` charge rhythm instead of pure `N03` spam; B8 Tiger: lower `N01 -> N08` follow-up spam boost from `2.8` to `1.55`)*
- `src/ReplicatedStorage/Shared/Table/BossPatternDataSheet.xlsx` *(align B6–B8 `RecoveryEndSec` with Small `1.3~1.5s` on `N01/N04` vs Medium `2.6~3.1s` on `N03/N06/N07/N08`; run `scripts/sync-content.ps1 -TablesOnly`)*
- `src/localization/WildHunter.csv` *(add EN+KO keys for `Boss_Banner_P058_Lure`, `Boss_Banner_P046_Counter`, `Boss_Banner_P056_Safe`, `Boss_Timeout_Detail`; run `scripts/sync-content.ps1 -LocalizationOnly`)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(apply P058 arming delay & pillar-crash `6.0s` `KnockedDown` + weaken, P046 3D spiked/hex barrier part instead of plain white highlight + crack-warning cue at `-0.7s`, broadcast remaining boss HP % in timeout sync payload)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau` *(render P056 green foot shield indicator when local player is inside cover shadow; render P058 yellow dashed guide beam from active dumbbell to nearest pillar; swap P046 warning banner to `"COUNTER NOW!"` at the same screen slot when reflect breaks)*
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau` *(latch timeout notice for `5.0s` on `timerExpiredSeq` with remaining boss HP % and next-step hint so `hideCallout()` on arena exit does NOT erase it)*
- `tests/unit/BossGimmickRules.spec.luau`, `tests/unit/BossMultiStageRules.spec.luau`, `tests/unit/BossNeutralHabitRules.spec.luau`

### Out of Scope (Do NOT touch)
- Do NOT change boss turn rate, tail `Weak` hitzone, knockdown wiggle pose, or stun dizzy stars (`TASK-254`).
- Do NOT change general 3-color melee/leap/ring ground telegraphs or `WildHunterHitFlash` (`TASK-255`).
- Do NOT change `Q/E/R` conditional skill bonuses, 3-tier damage popup styling, KO weapon hiding, or level-up modal deferral (`TASK-257`).
- Do NOT hand-edit generated `.txt`, `.rojo.csv`, or `LocalizationKeys.luau`; always use `scripts/sync-content.ps1`.

## 3. Reference
- `docs/B6_B7_B8_GAMEPLAY_REVIEW.md` (B6 cover feedback, B7 pillar-dumbbell link, B8 reflect->exhausted swap & timeout HP %).
- `docs/B6_B8_BOSS_COMBAT_EVALUATION.md` (§4.1 P056 HP threshold bug, §4.2 P058 instant spawn hit bug & Bull N06 weight, §4.3 B8 N08 launch & P046 reflect & timeout banner lines 1793 / 3290).
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau` (lines 1785–1820, 3275–3305).

## 4. Specification & Data Contracts
- **B6 Gorilla (`P056` Cover -> Guaranteed Large Burst)**:
  - `BossGimmickRules.P056_GROGGY_HP_THRESHOLD = 1.0` (always grants groggy on cover completion, even at HP 60%).
  - `BossGimmickRules.P056_GROGGY_DURATION_SEC = 5.5` (`GroggyExpose` `1.5x` dmg).
  - Client `BossTelegraphController` checks `BossGimmickRules.isPlayerCovered(...)` locally during `P056` and lights up a bright green ring/shield indicator under the local player's feet the instant they are safely covered.
- **B7 Bull (`P058` Tracking Dumbbell Fix + Pillar Crash Large Burst)**:
  ```luau
  BossGimmickRules.P058_ARM_DELAY_SEC = 1.5
  BossGimmickRules.P058_SPAWN_BACK_OFFSET = 6.0 -- spawns behind/above boss, never 8 studs in front on top of melee player
  BossGimmickRules.P058_PILLAR_DOWN_SEC = 6.0
  ```
  - Extend `TrackingDumbbellState` with `armedAt: number?` (optional for backward compatibility; defaults to `0`).
  - In `stepTrackingDumbbells`: while `now < (orb.armedAt or 0)`, dumbbell hovers/spins at spawn position without chasing or dealing player damage. Once `now >= armedAt`, chases target normally.
  - On pillar collision: return `weakenDurationSec = 10.0` (`1.50x` dmg) AND trigger `KnockedDown` (`6.0s`, `GroggyExpose`) on the boss (`PILLAR CRASH!`).
  - Client draws a bright yellow guide beam from each active dumbbell to its nearest unbroken `ArenaPillar` and shows `Boss_Banner_P058_Lure` on cast start.
  - `BossNeutralHabitRules` (`[107]` Bull): raise `N06` charge preference in close/mid range (allow `N06` from `8..42` studs on Bull with `followUpAfterCode = { N03 = "N06", N09 = "N06" }`, `followUpBoost = 2.0`).
- **B8 Tiger (`P046` Reflect -> Large Counter Burst & `N08` Anti-Frustration)**:
  - `BossGimmickRules.P046_REFLECT_DURATION_SEC = 3.0`, `BossGimmickRules.P046_CRACK_WARN_LEAD_SEC = 0.7`, `BossGimmickRules.P046_EXHAUSTED_DURATION_SEC = 4.5`.
  - In `buildP046`: after the `3.0s` `Reflect` window ends, set the `4.5s` exhausted window to `damageStateOverride = "GroggyExpose"` (`1.5x` dmg) instead of plain `Vulnerable`.
  - In `buildN08`: change impact from `Launch(24)` to `Knockback` (`knockbackDist = 10`, `downDurationSec = 0`) and set recovery to `2.70s` (`3.10s` if tail broken) so greatsword/heavy weapons have a real Medium burst window after dodging.
  - `DungeonRuntimeAdapter.ensureReflectShield`: attach a visible translucent cyan/purple geometric barrier shell (`BossReflectShield` icosahedron/ring parts around boss) rather than only a white body highlight; pulse/crack `0.7s` before expiry (`BossReflectBreak` cue).
- **Small / Medium / Large Burst Timing Matrix (B6–B8)**:
  - **Small (`1.3~1.5s`)**: `N01` (`1.40s`), `N04` (`1.50s`).
  - **Medium (`2.6~3.2s`)**: `N03` (`2.80s`, tail broken `3.30s`), `N06` (`2.70s`, tail broken `3.20s`), `N07` (`2.70s`, tail broken `3.20s`), `N08` (`2.70s`, tail broken `3.10s`).
  - **Large (`4.5~6.0s`, `GroggyExpose` `1.5x`)**: `P056` cover (`5.5s`), `P058` pillar crash (`6.0s` `KnockedDown`), `P046` reflect end (`4.5s`), `Tail` break (`5.5s` `KnockedDown` from `TASK-254`).
- **Timeout Notice Retention (`DungeonHudController.client.luau`)**:
  - Add pure helper or state guard so when `boss.timerExpiredSeq` increments, capture `lastTimeoutHpPct = math.ceil((boss.hp / math.max(1, boss.maxHp)) * 100)` and lock the callout slot with `Boss_Timeout_Detail` (showing remaining HP % + gear/party tip) for `5.0s`, immune to `hideCallout()` when `nextBoss == nil` upon teleporting back to the entrance.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `BossGimmickRules.spec.luau` verifies: `P056` grants `5.5s` groggy at HP 60% and 100%; `P058` does zero damage and zero movement during `1.5s` arming grace, then chases and triggers `6.0s` down + `1.5x` weaken on pillar collision; `P046` uses `3.0s` reflect -> `4.5s` `GroggyExpose`.
- [ ] `BossMultiStageRules.spec.luau` verifies: `N08` uses `Knockback(10)` (not `Launch(24)`), Medium recovery windows (`2.6~3.2s`) for `N03/N06/N07/N08`, and `P058` spawns behind boss with `armedAt = startTime + 1.5`.
- [ ] `BossNeutralHabitRules.spec.luau` verifies: B7 Bull selects `N06` after `N03`/`N09` and B8 Tiger `N01 -> N08` boost is reduced.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` runs cleanly (tables + EN/KO localization).
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-256.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
After editing BossPatternDataSheet.xlsx and src/localization/WildHunter.csv, run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1`.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-256.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
