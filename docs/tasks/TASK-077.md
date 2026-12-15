# TASK-077: Boss 2-Stage Aggro Door Seal, Full Boss Reset, 10s Clear Return & HP Scaling Polish

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: BossAction / Infra

## 1. Goal (1-2 sentences)
Decouple Boss Arena entry from combat lock so all 3 doorways seal ONLY when the Boss acquires aggro and starts attacking (or receives a first strike from inside the arena), fix the missing `"BossReset"` event so boss resets fully restore spawn position, combat state, `Idle` animation, and 1P HP, and enforce no boss respawn with immediate party-join lock + unified 10-second full-party return to Lobby on Boss kill.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/DungeonSessionRules.luau` *(on boss-zone empty reset, reset `bossScaling` immediately to 1P `baseMaxHp` with `pendingScaleDown = nil` instead of preserving stale party HP multiplier)*
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` *(remove auto-encounter-start from `enterBossZone`; trigger `startBossEncounter` in `stepFloor` on aggro within `bossAggroRadius` or in `applyBossHit` on first hit from inside `bossZonePlayers`; track `bossResetSeq`, `bossCleared`, `clearReturnAt`; reject `joinInstance`/`enterFloor` with `"BossAlreadyCleared"` once boss dies; remove boss respawn; emit `"BossReset"` and `"ClearReturnExpired"` events; rescale unbroken boss part-break thresholds proportionally in `syncBossHp`)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(detect `runtime.bossResetSeq ~= visual.lastBossResetSeq` and run full `Present.resetBossVisual`: home snap, telegraph/debris/breakFx/tint clear, `AnimationDriver.stop` + immediate `Boss_AshWyvern_Idle` playback; handle `"ClearReturnExpired"` to dissolve instance and return ALL dungeon members to Lobby; remove legacy 2.5s cage-carry auto-return on boss kill so cage carriers share the unified 10s clear return; push immediate HUD sync on `resolveZones` boss-zone enter/leave)*
- `tests/unit/DungeonSessionRules.spec.luau`, `tests/unit/DungeonRuntimeDomain.spec.luau` *(add unit coverage for 2-stage aggro seal, first-hit inside-arena seal, outside-arena hit rejection, full boss reset + 1P HP reset, `bossCleared` join block, and 10s `ClearReturnExpired` event)*

### Out of Scope (Do NOT touch)
- `DungeonLayoutRules.luau`, `FieldMobDomain.luau`, or Excel sheets *(already updated in `TASK-075..076`)*.
- `Solo -> Party` conversion, Dungeon Master nickname GUI, or 10s countdown HUD rendering *(handled in `TASK-078` — this ticket exposes `bossCleared` and `clearReturnAt` on `FloorRuntimeState` and stops boss respawn)*.
- Right-lane Buff Shrine *(handled in `TASK-079`)*.

## 3. Reference (Optional — KDS Reuse)
- `MonsterDataSheet.xlsx` already sets `AshWyvern (Id=101)` `AggroRadius = 48` and `ConstDataSheet.xlsx` sets `BossClearReturnDelaySec = 10` (from `TASK-076`).
- Check existing `tests/unit/CarryCageFlow.spec.luau` and `tests/unit/DungeonRuntimeDomain.spec.luau`: update assertions that previously expected 30s boss respawn or immediate barrier lock on `enterBossZone` to match the new 2-stage aggro & no-respawn spec.

## 4. Specification & Data Contracts

### 4.1 `DungeonSessionRules.luau`
1. In `unlockIfBossZoneEmpty(state, wasInBossZone)`:
   - When `wasInBossZone` and `countFlags(state.bossZonePlayers) == 0`:
     - `state.barrierActive = false`
     - `state.bossEncounterActive = false`
     - `state.encounterParticipants = {}`
     - **Reset `state.bossScaling` to fresh 1P baseline**: `state.bossScaling = freshEntity(state.bossScaling.baseMaxHp)` (`maxHp = baseMaxHp`, `currentHp = baseMaxHp`, `effectivePlayerCount = 1`, `pendingScaleDown = nil`).

### 4.2 `DungeonRuntimeDomain.luau`
Extend `FloorRuntimeState`:
```luau
	bossCleared: boolean,
	clearReturnAt: number?,
	bossResetSeq: number,
```
Extend `FloorStepEvent.kind`:
```luau
	kind: "PatternStarted" | "BossHitStart" | "BossHitEnd" | "BossRespawned" | "BossReset" | "ClearReturnExpired",
```
Required behavioral rules & edge cases:
1. **2-Stage Boss Entry vs Aggro Lock**:
   - `enterBossZone(world, data, userId, now)`:
     - Registers `bossZonePlayers[userId] = true` and updates `bossScaling` for current `bossZonePlayers` count.
     - **Does NOT call `startBossEncounter`**! `barrierActive` remains `false` so party members can enter/leave freely through all 3 doorways until aggro begins.
   - `stepFloor(world, data, ownerUserId, now, dt, candidates, rng)`:
     - Resolve `bossAggroRadius`: use `monster.aggroRadius` if finite and `> 0`, else fallback `48`.
     - If `not runtime.bossCleared and boss.phase ~= "Dead" and not session.bossEncounterActive`:
       - Filter `candidates` to alive players inside the Boss Arena (`candidate.alive ~= false and session.bossZonePlayers[candidate.userId] == true`) with `candidate.distance <= bossAggroRadius`.
       - If at least one candidate is within `bossAggroRadius`:
         - Call `DungeonSessionRules.startBossEncounter(session)` -> sets `bossEncounterActive = true`, `barrierActive = true`, and snapshots all current `bossZonePlayers` into `encounterParticipants`.
         - Immediately proceed in the same tick to target selection + `BossCombatFSM.startPattern` so the Boss begins its first attack and seals all 3 doorways simultaneously!
   - `applyBossHit(world, data, cmd, now)`:
     - If `runtime.bossCleared or runtime.boss.phase == "Dead"` -> reject `"BossDead"`.
     - If `not session.bossEncounterActive`:
       - If `not session.bossZonePlayers[cmd.userId]` -> reject `"NotBossParticipant"` (blocks hitting the boss from outside the arena).
       - Else (attacker is inside the Boss Arena and lands a first strike before aggro tick): call `DungeonSessionRules.startBossEncounter(session)` immediately to seal all 3 doorways and register all current `bossZonePlayers` as `encounterParticipants`, then apply the hit normally!
     - If `session.bossEncounterActive` and `not session.encounterParticipants[cmd.userId]` -> reject `"NotBossParticipant"`.
2. **Full Boss Reset (`bossResetSeq`)**:
   - In `resetEncounterBoss(floorState, data, floorCfg)`:
     - Resets `session.bossScaling` to fresh 1P (`baseMaxHp`, `currentHp = baseMaxHp`, `effectivePlayerCount = 1`, `pendingScaleDown = nil`).
     - Rebuilds `floorState.boss = freshBoss(data, floorCfg.bossMonsterId, floorState.session.bossScaling.maxHp)`.
     - Clears `threatByUserId = {}`, `patternCooldownUntil = {}`, `bossTargetUserId = nil`, `bossRespawnAt = nil`.
     - Increments `floorState.bossResetSeq += 1`.
   - Applies whenever `zoneShouldReset(wasActive, wasInZone, nextSession)` triggers in `leaveFloor`, `leaveBossZone`, or `onPlayerDeath` (and ONLY when `not runtime.bossCleared`).
3. **No Boss Respawn + Party Join Lock + 10s Clear Return**:
   - In `applyBossHit` when `hitResult.bossKilled == true`:
     - `nextFloor.bossCleared = true`
     - `nextFloor.bossRespawnAt = nil`
     - `local clearDelay = if data.bossClearReturnDelaySec ~= nil and data.bossClearReturnDelaySec >= 0 then data.bossClearReturnDelaySec else 10`
     - `nextFloor.clearReturnAt = now + clearDelay`
     - `session.barrierActive = false`, `session.bossEncounterActive = false`, `session.encounterParticipants = {}`
   - In `joinInstance` and `enterFloor`: if `runtime.bossCleared == true`, reject with `"BossAlreadyCleared"` (and exclude from `enterFloor` party search).
   - In `stepFloor`:
     - Remove automatic boss respawn when `bossCleared == true` (only allow legacy respawn if `not runtime.bossCleared and runtime.bossRespawnAt ~= nil`).
     - If `runtime.bossCleared and runtime.clearReturnAt ~= nil and now >= runtime.clearReturnAt`:
       - Clear `nextFloor.clearReturnAt = nil` and emit `{ floor = floorNumber, kind = "ClearReturnExpired" }`.
4. **Boss HP & Unbroken Part Threshold Scaling (`syncBossHp`)**:
   - When `scaling.maxHp` changes on an alive boss (`boss.phase ~= "Dead"`), preserve HP ratio (`scaling.currentHp`) AND for every unbroken part (`not part.broken` and `part.threshold > 0` with `partConfig.breakThresholdRatio > 0`), rescale `part.threshold = math.max(1, math.floor(scaling.maxHp * partConfig.breakThresholdRatio + 0.5))` while preserving `accumulated / oldThreshold` ratio so part breaks scale fairly with party size.

### 4.3 Runtime Adapter Wiring (`src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`)
1. **Visual Full Boss Reset (`Present.resetBossVisual(visual)`)**:
   - Define as `function Present.resetBossVisual(visual: FloorVisual)` on the existing `Present` table (adds **0** main-chunk locals; remember `DungeonRuntimeAdapter.luau` sits near Luau's 200 local-register limit at ~181 locals).
   - Track `lastBossResetSeq: number` on `FloorVisual` (init `0`).
   - Whenever `runtime.bossResetSeq ~= visual.lastBossResetSeq` (checked inside `refreshFloorVisual`, `stepFloor`, `onDied`, `resolveZones`, `tryLeave`):
     - Update `visual.lastBossResetSeq = runtime.bossResetSeq`.
     - Reset `visual.bossX = visual.layout.bossSpawn.x`, `visual.bossZ = visual.layout.bossSpawn.z`, `visual.bossYaw = C.BOSS_SPAWN_YAW`, `visual.lastMovedDistInPattern = 0`, `visual.snapRenderPending = true`.
     - Call `Present.clearTelegraph(visual)`, `Present.restoreBossPresentation(visual)`, `applyBossTint(visual, "None")`, `Present.presentBoss(visual, true)`.
     - **Reset animation immediately**: if `visual.bossModel ~= nil`, call `AnimationDriver.stop(visual.bossModel)`, `AnimationDriver.setSpeed(visual.bossModel, 1.0)`, and `playBossClip(visual.bossModel, "Boss_AshWyvern_Idle")`.
     - Call `updateBossTargets(visual, 0)` and `renderBossTransform(visual, 0)` so `snapRenderPending` snaps `bossRoot.CFrame` to `bossSpawn` immediately on the same tick!
2. **10s Clear Return Countdown Execution**:
   - When `stepFloor` emits `"ClearReturnExpired"`:
     - Call `local dissolved, ejected = DungeonRuntimeDomain.dissolveInstance(world, ownerUserId)`, set `world = dissolved`.
     - For every `userId` in `ejected`: `cancelAutoReturn(userId)`, clear `pendingRespawn[userId] = nil`, teleport player to `IdleLoopAdapter.getLobbyReturnPosition(userId) or C.LOBBY_RETURN`, `setActiveFloor(player, 0)`.
     - Call `Present.releaseInstance(ownerUserId)` and `Present.syncRoster()`, then **`return` immediately from `stepFloor`** (do NOT call `refreshFloorVisual`, `pushFloor`, or `stepFieldSwarm` on the just-dissolved instance!).
   - In `applyPlayerBossHit` (boss kill cage drop): **do NOT call `scheduleAutoReturn(recipient, floorNumber)`** (unified 10s countdown handles all members including cage carriers; `buildPayload` also excludes `runtime.bossCleared == true` from `canJoin`).
3. **Immediate HUD Sync on Boss-Zone Enter/Leave**:
   - In `resolveZones`: whenever `enterBossZone` or `leaveBossZone` succeeds, call `pushFloor(snap.floor)` and `refreshFloorVisual(floorModels[snap.floor])` immediately so scaled boss HP and door state update without waiting for the 0.5s sync tick.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/DungeonSessionRules.spec.luau` verifies `unlockIfBossZoneEmpty` resets `bossScaling` immediately to 1P `baseMaxHp` with `pendingScaleDown == nil`.
- [x] `tests/unit/DungeonRuntimeDomain.spec.luau` verifies:
  1. `enterBossZone` adds the player to `bossZonePlayers` with `barrierActive == false` and `bossEncounterActive == false` (a second party member can still enter and leave freely).
  2. Stepping with a player inside `bossZonePlayers` beyond `AggroRadius` (e.g., `60 > 48`) keeps doors open; moving within `AggroRadius` (e.g., `40 <= 48`) starts the encounter, seals `barrierActive = true`, and emits `PatternStarted` in the same step.
  3. Landing a first strike from inside `bossZonePlayers` before aggro seals `barrierActive = true` and applies damage; attacking from outside `bossZonePlayers` is rejected with `"NotBossParticipant"`.
  4. All boss-zone players dying or leaving triggers `resetEncounterBoss`, increments `bossResetSeq`, resets HP to 1P `baseMaxHp`, clears broken parts/threat/cooldowns, and opens doors (`barrierActive == false`).
  5. Killing the boss sets `bossCleared = true`, unlocks doors, rejects new party joins with `"BossAlreadyCleared"`, does NOT respawn the boss after 30s, and emits `"ClearReturnExpired"` at `now >= killedAt + 10`.
  6. Scaling boss HP 1P -> 2P proportionally rescales unbroken part-break thresholds while preserving accumulated break progress ratio.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + all Lune tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-077.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (no DungeonLayoutRules, FieldMobDomain, Excel sheets, DungeonHudController, or Buff Shrine edits).
Decouple enterBossZone from startBossEncounter so doors seal only on Boss aggro (alive bossZonePlayers within <= AggroRadius) or first strike from inside bossZonePlayers, track bossResetSeq to trigger Present.resetBossVisual (0 new main-chunk locals, calling updateBossTargets + renderBossTransform so bossRoot snaps immediately), remove boss respawn in favor of bossCleared + 10s ClearReturnExpired (returning immediately from stepFloor after dissolve and unifying cage carriers instead of 2.5s auto-return), and update existing unit tests that expected legacy instant-seal or 30s boss respawn.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, update TASK-077.md (Status -> DONE + Completion Note) and Section 6 of docs/CURSOR_SOLO_PROTOCOL.md, and report changed files and test summary concisely.
```

## 7. Completion Note
- **Date**: `2026-12-15`
- **Model**: `Grok 4.7 High`
- **verify.ps1**: `PASS 566/566 (72 files)` (`562 -> 566`). Localization unchanged at `365 keys`.
- `enterBossZone` only registers `bossZonePlayers` and scales HP. Doors stay open until `stepFloor` sees a living arena hunter at `distance <= aggroRadius` (sheet `48`, else `48`) or `applyBossHit` lands the first strike from inside the arena. Both call `startBossEncounter` and the aggro step starts the first pattern on that same tick. Hits from outside the arena return `"NotBossParticipant"`.
- Emptying an active arena (`onPlayerDeath`, `leaveFloor`, `leaveBossZone`, and only while `bossCleared == false`) runs `resetEncounterBoss`: `bossResetSeq += 1`, fresh 1P HP, cleared parts/threat/cooldowns, doors open. `unlockIfBossZoneEmpty` also snaps `bossScaling` to `freshEntity(baseMaxHp)` with `pendingScaleDown == nil`. The adapter watches `bossResetSeq` in `refreshFloorVisual`, `stepFloor`, `onDied`, `resolveZones`, and `tryLeave`, and `Present.resetBossVisual` snaps the boss home (0 new main-chunk locals) via `updateBossTargets` + `renderBossTransform`.
- A kill sets `bossCleared`, clears `bossRespawnAt`, and sets `clearReturnAt = now + BossClearReturnDelaySec` (fallback `10`). `joinInstance` returns `"BossAlreadyCleared"`. `enterFloor` skips cleared parties. `stepFloor` emits `"ClearReturnExpired"` once, then the adapter dissolves the instance, returns every member (including cage carriers) to the lobby, and returns immediately. The boss-kill cage path no longer calls `scheduleAutoReturn`. A non-cleared `bossRespawnAt` can still emit `"BossRespawned"`.
- Unbroken part thresholds rescale with `maxHp * breakThresholdRatio` and keep `accumulated / oldThreshold`. Broken parts stay put. `BossPartCombatSim` marks the encounter active before seeding a second participant, and `Zone1EconomyBalance` leaves the floor for a second kill instead of waiting out a 30s respawn.
