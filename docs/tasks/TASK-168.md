# TASK-168: Phase 1B — Server-Authoritative Boss Telegraph Judgment, `onHitBoss` Reward Guard, & Client 4-Layer `BossTelegraphController`

- **Owner**: Codex (Complex Cross-System Network Sync & Visual Telegraph Implementation) / Antigravity (Spec & Review)
- **Recommended Model**: `Codex` *(cross-system server/client sync, combat reward authority ordering, and 4-layer visual telegraph rendering per AGENTS.md)*
- **Depends On**: `TASK-167` (`BossPatternStageRules.luau`, `BossHazardRules.luau`, `BossCombatFSM.luau` `BossDamageState`)
- **Status**: DONE — full `scripts/verify.ps1` exit 0, `894/894` tests (97 files); Studio visual check pending (user)
- **Pillar**: BossAction

## 1. Goal
Complete **Phase 1** of [BOSS_PATTERN_AND_AGGRO_DESIGN.md](../BOSS_PATTERN_AND_AGGRO_DESIGN.md) by decoupling boss hit judgment from server-side visual telegraph parts, guarding `onHitBoss` combat rewards against `Invulnerable`/`Reflect` hits, and moving telegraph rendering to a 60FPS client-side 4-Layer Aion 2-style `BossTelegraphController`.

## 2. Scope & Files
### Create / Modify
- **Modify** `src/ReplicatedStorage/Shared/Config/RemoteNames.luau` — Add `BossTelegraphEvent = "BossTelegraphEvent"`.
- **Modify** `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau`:
  - Track monotonically increasing `bossCastSeq` per floor runtime (reset/kept unique across `bossResetSeq`).
  - Emit `"BossTrackStop"` in `FloorStepEvent` when `BossCombatFSM.step` emits `"TrackStop"`, and include `castId`, `stageId = 1`, `resetSeq` on `PatternStarted`, `BossTrackStop`, `BossHitStart`, `BossHitEnd`.
  - Forward `attackSerial`, `attackStartedAt`, `now` into `BossCombatFSM.applyHit`, and return `damageState`, `grantHitRewards`, `reflectedDamage` on `BossHitOutcome`.
  - Do NOT add `threatByUserId` when `hitResult.grantHitRewards == false`.
- **Modify** `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`:
  - Create & replicate `RemoteNames.BossTelegraphEvent`.
  - Replace `visual.telegraph` dependency in `Present.damageTelegraph` with server-authoritative `ActiveBossStage` (`BossPatternStageRules.ResolvedStageState`) so hit judgment works identically even with zero server telegraph Parts.
  - Update aim dynamically before `LockAtSec` (`BossPatternStageRules.updateAimBeforeLock`), emit `Spawn`, `Lock` (on `BossTrackStop`), `Cancel` (on stun/knockdown/partbreak/flinch/death/reset), `End` (on `BossHitEnd`), and `SnapshotSync` (when a participant enters/syncs) using `Workspace:GetServerTimeNow()`.
  - Remove server-side per-frame `TelegraphBase`/`TelegraphFill` Part creation and updates from `DungeonRuntimeAdapter`.
  - Return `(accepted: boolean, hpLost: number, meta: { grantHitRewards: boolean, damageState: string, reflectedDamage: number }?)` from `applyPlayerBossHit` (backward-compatible 3rd return value).
- **Modify** `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau`:
  - In `onHitBoss`, call `dungeonAdapter().applyPlayerBossHit` **before** committing hit rewards (`CombatGauge` gain, `FullChargeBuff`, `Lifesteal`) into `states[player.UserId]`.
  - When `bossAccepted == false` OR `meta.grantHitRewards == false`, preserve `Special (Q)` payment (`specialPaidSerial`) and attack rate-limit/cooldown, do NOT grant hit `CombatGauge` / `FullChargeBuff` / `Lifesteal`, and if `meta.reflectedDamage > 0`, route reflect damage to the player via `applyIncomingDamageToPlayer`.
- **Create** `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau` (and initialize from `DungeonHudController.client.luau` or `CombatController.client.luau`):
  - Listen to `BossTelegraphEvent` (`Spawn`, `Lock`, `Cancel`, `End`, `SnapshotSync`).
  - Discard stale `resetSeq` / out-of-order `seq` / already-expired packets via `BossPatternStageRules.isPacketStale`.
  - Render 60FPS 4-Layer Aion 2-style ground telegraphs interpolated against `Workspace:GetServerTimeNow()` for `Circle`, `Cone`, `Line`/`Rect` (plus clean extension switch for `Donut`, `Cross`, `Star`, `Pizza`, `ExpandingJumpRing`, `SafeArea`):
    - **Layer 1**: Crisp `Neon` outer rim outline (`Transparency 0.12`, high contrast on bright grass/snow).
    - **Layer 2**: Translucent base footprint (`Transparency 0.62`) + colorblind/silent directional markers (chevrons on `Line`, hatching/rim contrast by `DefenseTag`).
    - **Layer 3**: Smooth `0 → 1` expanding progress fill + `-0.20s` peak white-rim flash (single peak SFX dedupe if multiple telegraphs detonate at the same timestamp).
    - **Layer 4**: Brief detonation burst ring/light pillar on `hitStartServerTime` (`ReducedVfx` halves/skips non-essential burst particles while preserving Layers 1–3 at 100%).
  - Explicit cleanup on `Cancel`, `End`, floor leave, and character respawn.
- **Modify / Create Tests**:
  - Update `tests/unit/DungeonRuntimeDomain.spec.luau` to assert `castId`, `resetSeq`, `BossTrackStop`, `grantHitRewards == false` skipping threat accrual, and `reflectedDamage` propagation.
  - Ensure `tests/sim/BossClashSim.spec.luau` passes with all 56 legacy rows intact.

### Out of Scope (Do NOT touch)
- New floor patterns (`P001`–`P065` data rows in `BossPatternDataSheet.xlsx`) — handled in Phase 2 (`TASK-169+`).
- New `BossAggroRules.luau` threat decay / hysteresis / `Approach` movement — handled in Phase 3.
- `Boss.model.json` animation IDs or Studio 3D prefabs.
- `docs/HANDOFF.md`.

## 3. Specification & Data Contracts

### 3.1 Server-Authoritative Telegraph Lifecycle
1. On `PatternStarted`:
   - Build `ResolvedStageState` via `BossPatternStageRules.buildLegacyStageFromPattern` using `Workspace:GetServerTimeNow()` and `speedMult = if boss.isEnraged then boss.enrageSpeedMult else 1`.
   - Store on `visual.activeStage = stage` (pure data, NO Workspace `Part` container).
   - Broadcast `BossPatternStageRules.buildPacket("Spawn", stage, nowServer)` to players on that floor instance.
2. Each server tick while `visual.activeStage ~= nil and not visual.activeStage.locked`:
   - Call `BossPatternStageRules.updateAimBeforeLock(...)`. If `didLock` (or on `BossTrackStop` event), broadcast `"Lock"` packet with finalized `(originX, originZ, dirX, dirZ, lockAtServerTime, hitStartServerTime, hitEndServerTime)`.
3. On `BossHitStart`:
   - Evaluate every living non-cage-carrying `encounterParticipants` member directly against `visual.activeStage` via `BossPatternStageRules.isPointInGeometry(...)` (honoring any mid-telegraph `effectiveHitboxRange` shrink from part break).
   - Zero dependency on any client/server visual `Part`.
4. On `BossHitEnd`:
   - Clear `visual.activeStage = nil` and broadcast `"End"` packet.
5. On `Stunned` / `KnockedDown` / `PartBreak` / `Flinch` / `Dead` / `BossReset`:
   - Clear `visual.activeStage = nil` and broadcast `"Cancel"` packet with `{ resetSeq, castId, stageId }`.

### 3.2 `CombatRuntimeAdapter.onHitBoss` Reward Guard
```luau
-- Before committing result.nextState:
-- 1. Compute result = CombatSessionDomain.validateAndResolveHit(state, data, ...)
-- 2. Call dungeonAdapter().applyPlayerBossHit(player, { ..., attackSerial = attackSerial, attackStartedAt = attackStartedAt })
-- 3. If bossAccepted and (meta == nil or meta.grantHitRewards ~= false):
--      states[player.UserId] = result.nextState
--      applySpecialLifesteal(...)
--    Else:
--      Preserve only state.specialPaidSerial / cooldown / attackSerial tracking on states[player.UserId]
--      (NO CombatGauge gain, NO FullChargeBuff activation, NO Lifesteal)
--      If meta ~= nil and meta.reflectedDamage > 0 then
--          applyIncomingDamageToPlayer(player, meta.reflectedDamage, { alreadyCheatResolved = false })
--      end
```

### 3.3 Client `BossTelegraphController` Budget & Cleanup Rules
- Uses `Workspace:GetServerTimeNow()` exclusively for fill progress `(now - start) / (hitStart - start)`.
- `ReducedVfx` (`ClientSettingsStore`) keeps Layer 1–3 at 100% visibility and suppresses Layer 4 secondary sparks.
- Never plays peak sound twice within `0.08s` when overlapping telegraphs share a detonation timestamp.
- Cleans up all local Parts/Connections on `Cancel`, `End`, `ActiveDungeonFloor == 0`, or `resetSeq` change.

## 4. Acceptance Criteria (Automated Tests + Studio Checklist)
- [ ] `DungeonRuntimeDomain` unit tests verify `castId`, `resetSeq`, `BossTrackStop`, zero threat gain when `grantHitRewards == false`, and `reflectedDamage` propagation.
- [ ] Legacy 4 patterns (`56` rows) produce identical damage outcomes via server `ResolvedStageState` with zero server-side telegraph Parts.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content checks + all `lune` tests).
- [ ] **Pending User Studio Check**: Verify 60FPS 4-Layer client telegraphs (Circle/Cone/Line) match actual damage boundaries on B1F & Tutorial, vanish cleanly on Stun/PartBreak/Reset, and respect `ReducedVfx`.

## 5. Handoff Prompt (Copy & Paste)
> Assigned to: **`Codex`** *(complex cross-system server/client sync & 4-Layer client telegraph visuals)*
```text
Read docs/tasks/TASK-168.md (requires TASK-167 complete first) and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
On exit 0, update `Status` in `docs/tasks/TASK-168.md` to `DONE` (with pass totals) and list the concise Studio visual smoke checklist for the user.
```
