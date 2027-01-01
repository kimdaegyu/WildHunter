# TASK-308: G08 Flex Battle HUD Callouts, EN+KO Localization, Shrinking Timing Ring/Spotlight/Scoreboard VFX & SFX Wiring

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(EN+KO localization CSV sync, `SoundDataSheet.xlsx` SFX cues `125..129`, `BossGymComedyRules` callout preemption & VFX budget helpers, `BossGymComedyVfx` shrinking timing ring + near-arc vivid flash + stud-scaled overhead scoreboard/prompt badge + spotlight flash + shockwave & pride-collapse bursts, `DungeonHudController` non-overlapping callouts, and Lune presentation contract tests)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (PASS 1444/1444 tests across 131 files; filtered BossGymComedy 173/173, exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Wire player-facing **G08: Flex Battle (`근육 대결`)** presentation on the client — EN+KO callout localization, SFX cues (`125..129`), shrinking timing ring (`outerRingRadius -> innerRingRadius`) with near-arc color separation (`WAIT` warm-gold -> `ATTACK NOW!` vivid emerald-gold flash), stud-scaled overhead Flex Battle scoreboard (`0 : 0`) & timing prompt badge, early-miss comic clank, player round-win burst, boss round/champion shockwave rings, pride-collapse gold knockdown ring, and non-overlapping HUD callouts — driven strictly by the server packets implemented in `TASK-307` with ZERO extra mobile buttons.

## 2. Scope & Files
### Create / Modify
- `src/localization/WildHunter.csv` *(append 8 EN+KO G08 keys AND update `Cheat.TriggerGymComedy.Desc` / `Cheat.TriggerGymComedy.P1` to include `G08`, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` — NEVER hand-edit `WildHunter.rojo.csv` or `LocalizationKeys.luau`)*
- `src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx` *(append 5 G08 SFX rows `125..129`, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` — NEVER hand-edit `SoundDataSheet.txt`)*
- `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` *(extend `LOW_PRIORITY_COMEDY_CALLOUTS` inside `shouldPreemptCallout` to include `BossG08Spawn`, `BossG08Window`, `BossG08EarlyMiss`, `BossG08PlayerRound`, `BossG08BossRound`, `BossG08BossWin` while keeping `BossG08PlayerWin` able to preempt; add pure `resolveFlexBattleVfxCounts(reducedVfx)` helper)*
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau` *(register `BossG08Spawn`, `BossG08Window`, `BossG08EarlyMiss`, `BossG08PlayerRound`, `BossG08BossRound`, `BossG08PlayerWin`, `BossG08BossWin` in `CALLOUT_STYLES`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossGymComedyVfx.luau` *(handle all 6 `G08FlexBattle*` packets inside `handlePacket`, step active G08 shrinking timing ring & flash inside `step`, group ALL G08 runtime state into a single module-level table `g08State` to stay safely below Luau's 200-local register limit, and clean up ALL transient instances on `G08FlexBattleEnd` / `clear()`)*
- `tests/unit/BossGymComedyPresentation.spec.luau` *(extend with Lune tests verifying all 8 EN+KO G08 CSV & `LocalizationKeys` entries, all 5 `SoundDataSheet.txt` cues `125..129`, G08 `shouldPreemptCallout` non-overlap rules, and `resolveFlexBattleVfxCounts` budgets)*

### Out of Scope (Do NOT touch)
- `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `BossCombatFSM.luau`, `CheatRules.luau` (`TASK-307` already DONE)
- `ConstDataSheet.xlsx`, `BossClipTimingConfig.luau`, `DungeonTableLoader.luau` (`TASK-306` already DONE)
- `BossTelegraphController.luau`, `BossCutsceneDriver.luau`, `BossCombatOverlay.luau`
- Any lobby / Pen / CompanionGradeVisual / Environment files
- Roblox Studio prefabs (`TASK-305` already DONE), `Boss.model.json`, or `default.project.json`

## 3. Reference
- Server packet contract emitted by `TASK-307` (`src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`):
  - `G08FlexBattleSpawn`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, facingYawRad, podiumScale, deckTopY, outerRingRadius, innerRingRadius }`
  - `G08FlexBattleRound`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, roundIndex, playerWins, bossWins, phase, telegraphSec, windowSec, outerRingRadius, innerRingRadius }` *(where `phase` = `"Telegraph"` | `"Window"`)*
  - `G08FlexBattleHit`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, roundIndex, playerWins, bossWins, outcome, userId }` *(where `outcome` = `"EarlyLockedOut"` | `"PlayerRoundWon"` | `"BossRoundWon"`)*
  - `G08FlexBattleShockwave`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, roundIndex, radius, isChampion, isImpact }`
  - `G08FlexBattleCollapse`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, playerWins, bossWins, isKnockdown, downDurationSec }`
  - `G08FlexBattleEnd`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, reason, playerWins, bossWins }`
- Podium readability guidance (`TASK-305` Delivery Record): B13 (`113`) `podiumScale = 1.22`, `deckTopY = 1.0004`, `22 -> 12` studs; B15 (`115`) `podiumScale = 1.00`, `deckTopY = 0.8200`, `22 -> 11` studs; `UI_Overhead` at `Y = 23.5` (floor pivot); keep strong timing color contrast on the near arc since the boss partially occludes the far arc.
- Responsive UI rules: `docs/UI_GUIDELINES.md` (use existing `BossCallout` slot in `DungeonHudController`; never place UI in mobile bottom-right `Y >= 0.66`; ZERO new mobile buttons; all 3D `BillboardGui`s MUST use stud-scaled `UDim2.fromScale` — NEVER `UDim2.fromOffset`).

## 4. Specification & Data Contracts

### A. Localization (`src/localization/WildHunter.csv`)
Append these 8 rows (and update `Cheat.TriggerGymComedy.Desc` & `Cheat.TriggerGymComedy.P1` to list `G02/G03/G01/G04/G06/G05/G07/G08`), then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly`:

| Key | Source (EN) | ko (KO) |
|---|---|---|
| `Boss.Callout.G08.Spawn` | `Flex Battle! Wait for the green flash, then strike to win the Best-of-3!` | `근육 대결! 초록 신호가 뜰 때 공격해 3판 2선승으로 자존심을 꺾어라!` |
| `Boss.Callout.G08.Window` | `ATTACK NOW! Strike to counter the boss's pose!` | `지금 공격! 보스의 포즈를 받아쳐라!` |
| `Boss.Callout.G08.EarlyMiss` | `Too early! Wait for the ring to flash before attacking!` | `너무 빨랐다! 링이 초록으로 빛날 때까지 기다려라!` |
| `Boss.Callout.G08.PlayerRound` | `FLEX COUNTER! Boss's pride is cracking!` | `포즈 카운터 성공! 보스의 자존심에 금이 갔다!` |
| `Boss.Callout.G08.BossRound` | `Boss won the pose! Dodge the Flex Shockwave!` | `보스가 포즈에서 이겼다! 근육 압박 충격파를 회피하라!` |
| `Boss.Callout.G08.PlayerWin` | `PRIDE SHATTERED! Boss collapsed — unleash everything!` | `자존심 완전 붕괴! 보스가 쓰러졌다 — 지금 총공격하라!` |
| `Boss.Callout.G08.BossWin` | `Boss claimed the Flex Crown and is catching its breath!` | `보스가 근육 대결에서 승리하고 숨을 고른다!` |
| `Boss.Gimmick.FlexPodium` | `FLEX BATTLE` | `근육 대결` |

### B. Audio Cues (`src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx`)
Append 5 rows (IDs `125..129` — live table currently ends at Id `124` `BossCheatDayTantrum`) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`:

| Id | Key | Category | SpatialMode | AssetId | Volume | PlaybackSpeedMin | PlaybackSpeedMax | Looped | Cooldown | MaxConcurrent | Priority | MinDist | MaxDist | FadeIn | FadeOut | MaxDuration | Enabled | Note |
|---:|---|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| `125` | `BossFlexBattleSpawn` | `Combat` | `Global2D` | `rbxassetid://9119902088` | `0.88` | `1.04` | `1.14` | `0` | `0.2` | `2` | `86` | `0` | `0` | `0` | `0.10` | `1.5` | `1` | G08 Flex Battle posing podium fanfare chime |
| `126` | `BossFlexBattleWindow` | `Combat` | `Global2D` | `rbxassetid://9119144736` | `0.92` | `1.28` | `1.38` | `0` | `0.1` | `2` | `92` | `0` | `0` | `0` | `0.06` | `0.9` | `1` | G08 FlexWindow attack-now bright cue ping |
| `127` | `BossFlexBattleCounter` | `Combat` | `Global2D` | `rbxassetid://9119144736` | `0.94` | `1.12` | `1.24` | `0` | `0.1` | `2` | `92` | `0` | `0` | `0` | `0.08` | `1.2` | `1` | G08 player Flex Counter round-win impact |
| `128` | `BossFlexBattleShockwave` | `Combat` | `World3D` | `rbxassetid://9114863539` | `0.96` | `0.78` | `0.88` | `0` | `0.15` | `2` | `94` | `20` | `180` | `0` | `0.14` | `1.9` | `1` | G08 boss round/champion flex shockwave slam |
| `129` | `BossFlexBattleCollapse` | `Combat` | `Global2D` | `rbxassetid://9119902088` | `0.94` | `0.82` | `0.92` | `0` | `0.15` | `2` | `94` | `0` | `0` | `0` | `0.14` | `1.9` | `1` | G08 boss 2-loss pride shattered collapse |

### C. Pure Presentation Helpers (`BossGymComedyRules.luau`)
```luau
export type FlexBattleVfxCounts = {
	counterSparks: number,
	shockwaveDebris: number,
	collapseSparks: number,
}

-- Extend LOW_PRIORITY_COMEDY_CALLOUTS inside shouldPreemptCallout to include:
--   BossG08Spawn, BossG08Window, BossG08EarlyMiss, BossG08PlayerRound, BossG08BossRound, BossG08BossWin
-- (BossG08PlayerWin remains allowed to preempt high-priority callouts.)

-- Normal: { counterSparks = 10, shockwaveDebris = 10, collapseSparks = 12 }
-- reducedVfx = true: { counterSparks = 5, shockwaveDebris = 5, collapseSparks = 6 }
function BossGymComedyRules.resolveFlexBattleVfxCounts(reducedVfx: boolean?): FlexBattleVfxCounts
```

### D. HUD Callouts (`DungeonHudController.client.luau`)
Add 7 styles to `CALLOUT_STYLES`:
- `BossG08Spawn`: `Keys.Boss_Callout_G08_Spawn`, warm-gold `Color3.fromRGB(251, 191, 36)`, `durationSec = 2.6`
- `BossG08Window`: `Keys.Boss_Callout_G08_Window`, bright emerald `Color3.fromRGB(34, 197, 94)`, `durationSec = 0.85`
- `BossG08EarlyMiss`: `Keys.Boss_Callout_G08_EarlyMiss`, amber-orange `Color3.fromRGB(245, 158, 11)`, `durationSec = 1.1`
- `BossG08PlayerRound`: `Keys.Boss_Callout_G08_PlayerRound`, emerald-gold `Color3.fromRGB(52, 211, 153)`, `durationSec = 1.8`
- `BossG08BossRound`: `Keys.Boss_Callout_G08_BossRound`, orange-red `Color3.fromRGB(249, 115, 22)`, `durationSec = 1.8`
- `BossG08PlayerWin`: `Keys.Boss_Callout_G08_PlayerWin`, `goldColor`, `durationSec = 2.8`
- `BossG08BossWin`: `Keys.Boss_Callout_G08_BossWin`, slate-sky `Color3.fromRGB(148, 163, 184)`, `durationSec = 2.0`

### E. Client VFX & SFX (`BossGymComedyVfx.luau`)
Keep ALL G08 transient state inside a single module-level table (`g08State`) so `BossGymComedyVfx.luau` stays well below Luau's 200-local register limit. All spawned parts MUST have `Anchored = true, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false`, and all `BillboardGui`s MUST use stud-scaled `UDim2.fromScale`.
Handle all 6 `G08FlexBattle*` packets inside `BossGymComedyVfx.handlePacket(packet, deps)` and step the shrinking timing ring inside `BossGymComedyVfx.step(dt)`:
1. `G08FlexBattleSpawn`:
   - Clear any previous `g08State` visuals.
   - Play `"BossFlexBattleSpawn"` (Global2D).
   - Trigger `deps.banner("BossG08Spawn")`.
   - Spawn a persistent target inner ring (`radius = packet.innerRingRadius or 11`) at `(originX, floorY + 0.24, originZ)` in warm gold, plus a stud-scaled overhead scoreboard `BillboardGui` (`UDim2.fromScale(7.5, 2.4)`) at `(originX, floorY + 23.5 * (packet.podiumScale or 1.0), originZ)` showing `"FLEX BATTLE  0 : 0"` and status subtitle.
2. `G08FlexBattleRound`:
   - Update scoreboard text with `playerWins : bossWins` and `R{roundIndex}`.
   - If `packet.phase == "Telegraph"`:
     - Set subtitle to `"WAIT..."` (amber-gold) and start a shrinking outer timing ring (`outerRingRadius -> innerRingRadius` over `packet.telegraphSec`, stepped smoothly in `BossGymComedyVfx.step(dt)`).
   - If `packet.phase == "Window"`:
     - Play `"BossFlexBattleWindow"` (Global2D).
     - Trigger `deps.banner("BossG08Window")`.
     - Flash the inner ring & shrinking ring bright emerald-green (`Color3.fromRGB(34, 197, 94)`) and update scoreboard subtitle to `"ATTACK NOW!"` for `packet.windowSec`.
3. `G08FlexBattleHit`:
   - Update scoreboard `playerWins : bossWins`.
   - If `packet.outcome == "EarlyLockedOut"`:
     - Trigger `deps.banner("BossG08EarlyMiss")` and spawn a small amber clank puff (`0.35s`).
   - If `packet.outcome == "PlayerRoundWon"`:
     - Clear/hide active timing ring.
     - Play `"BossFlexBattleCounter"` (Global2D).
     - Trigger `deps.banner("BossG08PlayerRound")`.
     - Spawn emerald/gold counter sparks (`counts.counterSparks`) + flash ring at `(originX, floorY + 2.5, originZ)` (`0.55s`).
   - If `packet.outcome == "BossRoundWon"`:
     - Clear/hide active timing ring.
     - Trigger `deps.banner("BossG08BossRound")`.
4. `G08FlexBattleShockwave`:
   - If `packet.isImpact ~= true`:
     - Spawn an expanding orange-red (`isChampion` -> crimson-gold) warning ring of `packet.radius` at `(originX, floorY + 0.24, originZ)` (`0.42s`).
   - If `packet.isImpact == true`:
     - Play `"BossFlexBattleShockwave"` at `(originX, floorY + 1.5, originZ)`.
     - Burst a bright shockwave ring of `packet.radius` + `counts.shockwaveDebris` arcing sparks (`0.55s`).
5. `G08FlexBattleCollapse`:
   - Hide timing rings & scoreboard.
   - If `packet.isKnockdown ~= true`:
     - Play `"BossFlexBattleCollapse"` (Global2D).
     - Trigger `deps.banner("BossG08PlayerWin")`.
     - Spawn dramatic gold/crimson shattered-pride sparks (`counts.collapseSparks`) around `(originX, floorY + 3.0, originZ)` (`1.2s`).
   - If `packet.isKnockdown == true`:
     - Spawn a gold knockdown reward ring at `(originX, floorY + 0.3, originZ)` (`0.75s`).
6. `G08FlexBattleEnd`:
   - Clear ALL G08 transient visuals (`g08State` target ring, shrinking ring, scoreboard, shockwave/collapse effects) immediately.
   - If `packet.reason == "BossWin"`, trigger `deps.banner("BossG08BossWin")`.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/BossGymComedyPresentation.spec.luau` verifies all 8 G08 EN+KO localization entries (`WildHunter.csv` + `LocalizationKeys.luau`), all 5 G08 `SoundDataSheet.txt` cues (`125..129`), `shouldPreemptCallout` G08 non-overlap priority (`BossG08Spawn`/`BossG08Window`/`BossG08EarlyMiss`/`BossG08PlayerRound`/`BossG08BossRound`/`BossG08BossWin` vs `BossG08PlayerWin`), and `resolveFlexBattleVfxCounts` budgets (normal + reducedVfx).
- [x] `scripts/sync-content.ps1 -LocalizationOnly` and `scripts/sync-content.ps1 -TablesOnly` ran cleanly (no stale generated files).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-307.md and docs/tasks/TASK-308.md, and implement strictly within TASK-308's Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (especially DungeonRuntimeDomain, DungeonRuntimeAdapter, BossCombatFSM, CheatRules, BossTelegraphController, BossCutsceneDriver, BossCombatOverlay, or any lobby/Pen files).
Never hand-edit generated files (WildHunter.rojo.csv, LocalizationKeys.luau, SoundDataSheet.txt): edit WildHunter.csv (append 8 G08 keys and update Cheat.TriggerGymComedy.Desc/P1 to include G08) and SoundDataSheet.xlsx (IDs 125..129), then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` and `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Keep all G08 transient state inside a single module-level table (`g08State`) in BossGymComedyVfx.luau to stay well below Luau's 200-local register limit.
Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossGymComedy -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-308.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
