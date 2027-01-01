# TASK-307: G08 Flex Battle Server Authority, Existing Attack Input Timing Hook, Best-of-3 Shockwaves, Pride Collapse & F7 Cheat Wiring

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon` *(cross-system server/domain authority, `DungeonRuntimeDomain` G08 selection/stepping/existing-attack-input `onFlexBattleBossHit` wiring, Best-of-3 round & champion shockwaves, `PrideCollapse` -> `5.5s` `GroggyExpose` with `Death > TailBreak > ExternalInterrupt` priority, `DungeonRuntimeAdapter` `G08FlexPodium` cloning/cleanup, `TASK-305` `Boss_Gym_Intro_Flex` / `Boss_Common_HitFlinch` / `Boss_Common_StompWave` / `Boss_Gym_Defeat_FallBack` (`Looped = false` override + baseline lift) playback, `G08FlexBattle*` client packets & `DungeonStateSync.boss.comedy` sync, F7 `TriggerGymComedy` G08 support, and deterministic Lune tests)*
- **Fallback Escalation**: Owned directly by Antigravity (`Gemini Neon`).
- **Status**: DONE (PASS 1441/1441 tests across 131 files, exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Integrate **G08: Flex Battle (`근육 대결`)** end-to-end on the server across `DungeonRuntimeDomain`, `DungeonRuntimeAdapter`, and `CheatRules` so B13 Polar Bear (`113`) and B15 Cute Pomeranian (`115`) spawn `G08FlexPodium`, run onto the posing stage, challenge solo or 4-player parties to a Best-of-3 timing showdown driven strictly by existing attack inputs (`applyBossHit` — zero extra mobile buttons), trigger `Boss_Common_HitFlinch` on player round wins, `Boss_Common_StompWave` shockwaves on boss round/champion wins, and `Boss_Gym_Defeat_FallBack` (`Looped = false`) -> `5.5s` `GroggyExpose` on player 2-win victory, with F7 `TriggerGymComedy` (`G08`/`8`/`flexbattle`/`flex-battle`/`flex`) support and strict `Death > TailBreak > ExternalInterrupt` cleanup.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` *(add G08 `FloorStepEvent` kinds & fields, `BossHitOutcome` G08 timing-hit fields, G08 selection & `forceTriggerGymComedy("G08")`, `applyBossHit` `onFlexBattleBossHit` integration with per-`userId` early lockout and `Death > TailBreak > ExternalInterrupt` cancellation, `stepFloor` stepping across `PodiumDrop -> RunToPodium -> RoundTelegraph -> FlexWindow -> RoundResult -> PrideCollapse / ChampionPose / Exhausted -> Resolved_PlayerWin / Resolved_BossWin`, `BossCombatFSM.applyComedyKnockdown` (`5.5s` `GroggyExpose`), and full cleanup on reset/timeout/leave)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(clone `ServerStorage.Prefabs.GymProps.G08FlexPodium` with whitebox fallback at `podiumScale` & `facingYawRad`; drive `Boss_Common_Chase_Loop` run to podium, `Boss_Gym_Intro_Flex` (`1.0x`) on deck, `Boss_Common_HitFlinch` (`0.58181818x`) on player round win, `Boss_Common_StompWave` (`1.77777778x`) + shockwave AoE hit resolution (`R=22` round / `R=26` champion) on boss win, `Boss_Gym_Defeat_FallBack` (`Looped = false` override + `collapseBaselineLift` `0.10 / 0.20`) -> `GroggyExpose` static hold, and `Boss_Common_Exhausted_Tired`; broadcast `G08FlexBattle*` packets from both `stepFloor` and `applyBossHit`, and extend `DungeonStateSync.boss.comedy`)*
- `src/ReplicatedStorage/Shared/Rules/CheatRules.luau` *(extend `TriggerGymComedySpec` & `parseTriggerGymComedy` to accept `"g08"`, `"8"`, `"flexbattle"`, `"flex-battle"`, `"flex"` -> `"G08"`, and set `param1Default = "G08"` for rapid Studio playtesting)*
- `tests/unit/BossGymComedyDomain.spec.luau` *(extend with deterministic Lune server-authority integration tests covering G08 spawn/podium placement, existing-attack `applyBossHit` timing counter & per-`userId` early lockout across solo and 4-player parties, player 2-0/2-1 win -> `PrideCollapse` -> `5.5s` `GroggyExpose`, boss 2-0 win -> round & champion shockwaves -> `Exhausted` -> `Resolved_BossWin`, Death & Tail-break priority across subPhases, `forceTriggerGymComedy("G08")`, and reset/timeout/leave cleanup)*
- `tests/unit/CheatRules.spec.luau` *(extend `parseTriggerGymComedy` tests for `"G08"`, `"8"`, `"flexbattle"`, `"flex-battle"`, `"flex"`)*

### Out of Scope (Do NOT touch)
- Client HUD callouts, localization (`WildHunter.csv`), shrinking timing ring / spotlight / scoreboard VFX, and SFX (`SoundDataSheet.xlsx`) (`TASK-308`, owned by Cursor `Grok 4.7 High`)
- `BossGymComedyRules.luau`, `ConstDataSheet.xlsx`, `DungeonTableLoader.luau` (`TASK-306` already DONE)
- Any lobby / Pen / CompanionGradeVisual / Environment files
- Roblox Studio prefabs (`TASK-305` already DONE), `Boss.model.json`, or `default.project.json`

## 3. Reference
- Pure rules & types: `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` (`TASK-306`)
- Studio prefab, `podiumScale`, `deckTopY`, timing-ring radii, `collapseBaselineLift`, and native clip speeds/exceptions: `docs/tasks/TASK-305.md` (`## Delivery Record`)
- Design rules: `docs/BOSS_GYM_COMEDY_PLAN.md` (Section 2, Section 4 `G08 Flex Battle`, Section 6 `구현 시 지킬 사항`)

## 4. Specification & Data Contracts
- **Server Authority & Single-Resolution Rules**:
  1. `DungeonRuntimeDomain` selects among unused `{ "G02", "G03", "G01", "G04", "G06", "G05", "G07", "G08" }` strictly AFTER signature budget slots & B15 `P035` reservation (`HP <= 0.30`).
  2. Existing player attacks (`applyBossHit`) drive G08 timing directly without any extra remote or mobile button:
     - `Death > TailBreak > ExternalInterrupt` always takes priority.
     - During `RoundTelegraph` (past `0.20s` grace), `onFlexBattleBossHit` locks out ONLY the offending `userId` for `0.40s` and reports `comedyFlexBattleOutcome = "EarlyLockedOut"`.
     - During `FlexWindow`, a non-locked-out hit wins the round immediately (`comedyFlexBattleOutcome = "PlayerRoundWon"`, `playerWins += 1`, transitions to `RoundResult`).
  3. On `FlexBattleShockwaveImpact`, server evaluates all live non-downed, non-invulnerable boss-zone players (respecting jump/dodge via `JumpOrDodge`) within `radius` (`22` round / `26` champion) via `BossGymComedyRules.evaluateFlexBattleShockwaveHit`.
  4. On player 2-win victory (`FlexBattleCollapseKnockdown`), boss enters `BossCombatFSM.applyComedyKnockdown` (`5.5s` `GroggyExpose`).
  5. Encounter reset/timeout/leave/cancel destroys `G08FlexPodium` and clears `activeComedy`.
- **Server -> Client Packet Contract (for `TASK-308`)**:
  - `G08FlexBattleSpawn`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = podiumX, originZ = podiumZ, floorY, facingYawRad, podiumScale, deckTopY, outerRingRadius, innerRingRadius }`
  - `G08FlexBattleRound`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = podiumX, originZ = podiumZ, floorY, roundIndex, playerWins, bossWins, phase, telegraphSec, windowSec, outerRingRadius, innerRingRadius }` *(where `phase` = `"Telegraph"` | `"Window"`)*
  - `G08FlexBattleHit`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = podiumX, originZ = podiumZ, floorY, roundIndex, playerWins, bossWins, outcome, userId }` *(where `outcome` = `"EarlyLockedOut"` | `"PlayerRoundWon"` | `"BossRoundWon"`)*
  - `G08FlexBattleShockwave`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = podiumX, originZ = podiumZ, floorY, roundIndex, radius, isChampion, isImpact }`
  - `G08FlexBattleCollapse`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = podiumX, originZ = podiumZ, floorY, playerWins, bossWins, isKnockdown, downDurationSec }`
  - `G08FlexBattleEnd`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = bossX, originZ = bossZ, floorY, reason, playerWins, bossWins }`
  - `DungeonStateSync` `boss.comedy` when `G08`: `{ patternId = "G08", subPhase, instanceId, roundIndex, playerWins, bossWins, outerRingRadius, innerRingRadius }`

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/BossGymComedyDomain.spec.luau` passes all G02..G08 server-authority, existing-attack timing counter & per-`userId` early lockout, player 2-win collapse -> `5.5s` `GroggyExpose`, boss 2-win shockwaves -> `Exhausted` -> `Resolved_BossWin`, Tail-break/death priority, `forceTriggerGymComedy("G08")`, and reset/timeout/leave cleanup tests.
- [x] `tests/unit/CheatRules.spec.luau` verifies `parseTriggerGymComedy` for `"G08"`, `"8"`, `"flexbattle"`, `"flex-battle"`, `"flex"`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).
- [x] Zero Roblox engine globals inside `DungeonRuntimeDomain.luau` and `CheatRules.luau`.

## 6. Handoff Prompt (Copy & Paste)
> Executed directly by Antigravity (`Gemini Neon`) in this session.
