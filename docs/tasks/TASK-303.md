# TASK-303: G07 Cheat Day Server Authority, Party Simultaneous Pickup, Heal & ATK Buffs, Belly Slam, Tantrum Knockdown & F7 Cheat Wiring

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon` *(cross-system server/domain authority, `DungeonRuntimeDomain` G07 selection/stepping/player-priority simultaneous pickup, instant player HP heal & stackable ATK buff, boss eat -> belly slam shockwave & 3/3 all-stolen tantrum -> `5.0s` `GroggyExpose` with `Death > TailBreak > ExternalInterrupt` priority, `DungeonRuntimeAdapter` `G07CheatBurger`/`G07CheatPizza`/`G07CheatChicken` cloning/cleanup, `TASK-301` face-down `-90°` tantrum & groggy hip compensation, `G07CheatDay*` client packets & `DungeonStateSync.boss.comedy` sync, F7 `TriggerGymComedy` G07 support, and deterministic Lune tests)*
- **Fallback Escalation**: Owned directly by Antigravity (`Gemini Neon`).
- **Status**: DONE (PASS 1419/1419 tests across 131 files, exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Integrate **G07: Cheat Day (`음식 쟁탈전`)** end-to-end on the server across `DungeonRuntimeDomain`, `DungeonRuntimeAdapter`, and `CheatRules` so B13 Polar Bear (`113`) and B15 Cute Pomeranian (`115`) spawn 3 Cheat Day dishes (`G07CheatBurger`, `G07CheatPizza`, `G07CheatChicken`) in a triangular spread, race party members for pickups with deterministic player-priority & distance/`userId` tie-breaking, grant claiming players instant HP heal (`+25%`) and stackable ATK buff (`+25%` per stack up to 2 stacks for `10s`), trigger boss eat -> belly slam (`Boss_Common_LeapSlam` ×2.20) when the boss eats a dish or 3/3 all-stolen tantrum (`Boss_Common_Knockdown_Flail_Loop` with `-90°` face-down trim + groggy hip compensation -> `5.0s` `GroggyExpose`), and support F7 `TriggerGymComedy` (`G07`/`7`/`cheatday`/`food`) with strict `Death > TailBreak > ExternalInterrupt` priority and zero leaks on reset/timeout/leave.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` *(add G07 `FloorStepEvent` kinds & fields, per-player `cheatDayBuffs` map on `FloorState`, `players` position samples in `ComedyStepContext`, G07 selection & `forceTriggerGymComedy` support, stepping across `FoodDrop -> FoodRace -> BossEat -> BellySlam / Tantrum / Exhausted -> Resolved_TantrumDown / Resolved_Fed`, deterministic player-priority simultaneous pickup granting instant heal event + stackable `cheatDayBuffs` ATK multiplier in `applyPlayerAttack`, `BossCombatFSM.applyComedyKnockdown` (`5.0s` `GroggyExpose`), `Death > TailBreak > ExternalInterrupt` cancellation, and full cleanup on reset/timeout/leave)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(clone `ServerStorage.Prefabs.GymProps.G07CheatBurger` / `G07CheatPizza` / `G07CheatChicken` with whitebox fallbacks; pass live boss-zone player samples into `ComedyStepContext`; apply instant player HP heal on `ComedyCheatDayPlayerClaimed`; drive `Boss_Common_Charge_Sprint_Loop` race chase, `Boss_Gym_Comedy_ProteinDrink` ×2.10 eat, `Boss_Common_LeapSlam` ×2.20 belly slam + 24-stud AoE hit resolution, and `Boss_Common_Knockdown_Flail_Loop` `-90°` face-down tantrum + `0.35s` `Boss_Common_Knockdown_Loop` hip-compensated groggy blend per `TASK-301`; broadcast `G07CheatDay*` packets and extend `DungeonStateSync.boss.comedy`)*
- `src/ReplicatedStorage/Shared/Rules/CheatRules.luau` *(extend `TriggerGymComedySpec` & `parseTriggerGymComedy` to accept `"g07"`, `"7"`, `"cheatday"`, `"cheat-day"`, `"food"` -> `"G07"`, and set `param1Default = "G07"` for rapid Studio playtesting)*
- `tests/unit/BossGymComedyDomain.spec.luau` *(extend with deterministic Lune server-authority integration tests covering G07 spawn/3-dish triangular spread, 4-player party simultaneous pickup tie-breaks + instant heal + stackable ATK buff applied in `applyPlayerAttack` + expiry, boss eat -> belly slam -> race resume -> `Exhausted` -> `Resolved_Fed`, 3/3 all-stolen -> `Tantrum` -> `5.0s` `GroggyExpose`, Death & Tail-break priority across `FoodRace`/`BossEat`/`BellySlam`/`Tantrum`, `forceTriggerGymComedy("G07")`, and reset/timeout/leave cleanup)*
- `tests/unit/CheatRules.spec.luau` *(extend `parseTriggerGymComedy` tests for `"G07"`, `"7"`, `"cheatday"`, `"cheat-day"`, `"food"`)*

### Out of Scope (Do NOT touch)
- Client HUD callouts, localization (`WildHunter.csv`), food beacon/steam/buff-aura/belly-slam/tantrum VFX, and SFX (`SoundDataSheet.xlsx`) (`TASK-304`, owned by Cursor `Grok 4.7 High`)
- `BossGymComedyRules.luau`, `ConstDataSheet.xlsx`, `DungeonTableLoader.luau` (`TASK-302` already DONE)
- Any lobby / Pen / CompanionGradeVisual / Environment files
- Roblox Studio prefabs (`TASK-301` already DONE), `Boss.model.json`, or `default.project.json`

## 3. Reference
- Pure rules & types: `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` (`TASK-302`)
- Studio prefabs, `tantrumDownwardTrim`, `-90°` face-down tantrum & groggy hip compensation, belly-slam & eat timings: `docs/tasks/TASK-301.md` (`## Delivery Record`)
- Design rules: `docs/BOSS_GYM_COMEDY_PLAN.md` (Section 2, Section 4 `G07 Cheat Day`, Section 6 `구현 시 지킬 사항`)

## 4. Specification & Data Contracts
- **Server Authority & Single-Resolution Rules**:
  1. `DungeonRuntimeDomain` selects among unused `{ "G02", "G03", "G01", "G04", "G06", "G05", "G07" }` strictly AFTER signature budget slots & B15 `P035` reservation (`HP <= 0.30`).
  2. During `FoodRace`, server passes live boss-zone player position samples into `BossGymComedyRules.stepCheatDay`. Every dish is claimed AT MOST ONCE with player priority over boss and `(distSq, userId)` deterministic tie-breaking.
  3. On `CheatDayPlayerClaimed`, domain updates `floor.cheatDayBuffs[userId]` via `BossGymComedyRules.grantCheatDayBuff` (stacking up to 2 stacks = `+50%` ATK, duration `10s`, applied in `applyPlayerAttack`) and emits `ComedyCheatDayPlayerClaimed` with `healRatio = 0.25` so adapter heals that player immediately.
  4. On `CheatDayBellySlamImpact`, server evaluates all live non-downed, non-invulnerable boss-zone players (respecting jump height `>= 3.2` studs) within `bellySlamRadius` (`24` studs) via `BossGymComedyRules.evaluateCheatDayBellySlamHit` and deals `bellySlamDamage`.
  5. When players claim all 3 dishes (`bossClaimedCount == 0`), boss enters `Tantrum` (`1.60s`) -> `BossCombatFSM.applyComedyKnockdown` (`5.0s` `GroggyExpose`).
  6. Boss death has exclusive priority over `BossEat`/`BellySlam`/`Tantrum`; Tail break during any G07 subPhase cancels G07 cleanly (granting zero knockdown); encounter reset/timeout/leave destroys all remaining food props and clears `activeComedy` & `cheatDayBuffs`.
- **Server -> Client Packet Contract (for `TASK-304`)**:
  - `G07CheatDaySpawn`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = bossX, originZ = bossZ, floorY, foodScale, pickupRadius, foods = { { slotIndex, foodKind, x, z } } }`
  - `G07CheatDayClaim`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = x, originZ = z, floorY, slotIndex, foodKind, claimedBy, userId, playerClaimedCount, bossClaimedCount, stacks, healRatio }`
  - `G07CheatDayBellySlam`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX, originZ, floorY, radius, isImpact }`
  - `G07CheatDayTantrum`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = bossX, originZ = bossZ, floorY, isKnockdown, downDurationSec }`
  - `G07CheatDayEnd`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX = bossX, originZ = bossZ, floorY, reason }`
  - `DungeonStateSync` `boss.comedy` when `G07`: `{ patternId = "G07", subPhase, instanceId, playerClaimedCount, bossClaimedCount, remainingCount, targetSlotIndex }`

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/BossGymComedyDomain.spec.luau` passes all G02..G07 server-authority, party simultaneous pickup tie-break, heal & stackable ATK buff, boss eat -> belly slam -> `Resolved_Fed`, 3/3 all-stolen -> `Tantrum` -> `5.0s` `GroggyExpose`, Tail-break/death priority, `forceTriggerGymComedy("G07")`, and reset/timeout/leave cleanup tests.
- [x] `tests/unit/CheatRules.spec.luau` verifies `parseTriggerGymComedy` for `"G07"`, `"7"`, `"cheatday"`, `"cheat-day"`, `"food"`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).
- [x] Zero Roblox engine globals inside `DungeonRuntimeDomain.luau` and `CheatRules.luau`.

## 6. Handoff Prompt (Copy & Paste)
> Executed directly by Antigravity (`Gemini Neon`) in this session.
