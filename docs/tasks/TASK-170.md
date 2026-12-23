# TASK-170: Phase 2B — Tutorial (`100`) & B1F (`101`) Pattern Sheets, Phase 2 SFX, Multi-Stage/Hazard & `JustDodge` Adapter Wiring, & Client Jump-Ring/Residual VFX

- **Owner**: Cursor (Implementation via Direct Copy-Paste Handoff) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Claude Sonnet 5.5` *(cross-system server/client sync, combat i-frame authority, multi-stage hazard lifecycle, and Excel content pipeline integration per AGENTS.md)*
- **Depends On**: `TASK-169` (`BossMultiStageRules.luau`, `JustDodgeRules.luau`, `VfxContractRules.bossPatternPhase2VfxManifest`, per-player `Reflect` dedupe — `DONE`)
- **Status**: DONE (`verify.ps1` exit 0; 918/918 tests, 100 files; Studio playtest pending)
- **Pillar**: BossAction

## 1. Goal
Complete **Phase 2** of [BOSS_PATTERN_AND_AGGRO_DESIGN.md](../BOSS_PATTERN_AND_AGGRO_DESIGN.md) by connecting the pure-Luau rules from `TASK-169` end-to-end into live gameplay for **Tutorial Buff Chick (`MonsterId = 100`)** and **B1F Rabbit (`MonsterId = 101`)**:
1. Add the 3 Phase 2 SFX rows (`BossTelegraphPeak`, `BossJumpWave`, `BossChargeHum`) to `SoundDataSheet.xlsx` and the Phase 2 patterns (`P065`, `P045`, `P041`, `P010` for `100`; `P065`, `P001_RingDonut`, `P001_Cross` for `101`) to `BossPatternDataSheet.xlsx` + sync `.txt` via `scripts/sync-content.ps1 -TablesOnly`.
2. Upgrade `DungeonTableLoader.luau` and `BossCombatFSM.luau` to support all 9 known `TelegraphShape` values (strictly rejecting unknown shapes — never silently coercing to `"Cone"`) and optional `CastDamageState` / `ActiveDamageState` / `RecoveryDamageState` columns.
3. Wire `BossMultiStageRules`, `BossHazardRules`, and `JustDodgeRules` into `DungeonRuntimeAdapter.luau` and `CombatRuntimeAdapter.luau` (multi-stage clock without duplicate hits, mid-cast Tail-break Stage 2 cancellation, `ExpandingJumpRing` swept + `footY` jump clearance, `P045` residual `Periodic` zone, `DodgeRoll`-only `+15` gauge Just Dodge, `Blockable` `+10%` `3.0s` duration-refresh boss vulnerability).
4. Upgrade `BossTelegraphController.luau` and `CombatController.client.luau` to animate 60FPS expanding purple `ExpandingJumpRing` waves (`BossJumpWave`), `Periodic` residual zones, `BossChargeHum`, `BossTelegraphPeak`, and `VFX_JustDodge_Flash` + immediate HUD gauge sync.

## 2. Scope & Files
### Create / Modify
- **Modify** `src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx` *(then run `scripts/sync-content.ps1 -TablesOnly` to regenerate `SoundDataSheet.txt`)*
- **Modify** `src/ReplicatedStorage/Shared/Table/BossPatternDataSheet.xlsx` *(then run `scripts/sync-content.ps1 -TablesOnly` to regenerate `BossPatternDataSheet.txt`)*
- **Modify** `src/ReplicatedStorage/Shared/Rules/BossCombatFSM.luau` — expand `TelegraphShape` union to all 9 known shapes (`Circle | Cone | Rect | Line | Donut | Cross | Star | Pizza | ExpandingJumpRing | Ring`).
- **Modify** `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau` — support all 9 shapes (reject/skip rows with unknown `TelegraphShape` instead of coercing to `"Cone"`), and parse optional `CastDamageState`, `ActiveDamageState`, `RecoveryDamageState` columns.
- **Modify** `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau` — track `dodgeSerial` & `lastJustDodgeSerialByUser`, evaluate `JustDodgeRules` in `applyBossImpactToPlayer` (passing `defenseTag`, blocking `DodgeRoll` on `"Jump"` while honoring `"Wakeup"` / `"Cheat"`), grant `+15` gauge once per `dodgeSerial`, and return `{ justDodged, triggerBlockableVuln, nextGauge }` + send them on `CombatCcEvent`.
- **Modify** `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` — wire `BossMultiStageRules` (`CastPlan`), `BossHazardRules` (`HazardWorld`), `JustDodgeRules` (`bossVulnUntil` refresh & incremental boss hit damage multiplier), mid-cast Tail-break Stage 2 cancellation, and `ExpandingJumpRing` / residual hazard packets.
- **Modify** `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau` — animate 60FPS `ExpandingJumpRing` (`Swept`) radius growth + `↑` markers + `BossJumpWave` SFX, render `Periodic` residual zones cleanly without re-flashing/re-bursting, and play `BossChargeHum` on heavy cast start.
- **Modify** `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau` — play `VFX_JustDodge_Flash` + amber/cyan popup on `justDodged == true` and sync `combatState.combatGauge` when `body.nextGauge` is present.
- **Modify Tests**:
  - `tests/unit/SoundTableLoader.spec.luau` — verify `BossTelegraphPeak`, `BossJumpWave`, `BossChargeHum` load cleanly.
  - `tests/unit/DungeonTableLoader.spec.luau` — verify all 9 shapes load, unknown `TelegraphShape` is rejected (never coerced to `"Cone"`), and optional `CastDamageState`/`ActiveDamageState`/`RecoveryDamageState` parse.
  - `tests/unit/AnimationContractRules.spec.luau` & `tests/unit/BossPatternStageRules.spec.luau` — replace brittle hardcoded `== 56` row count with structural integrity checks across all boss rows (`100..113`).
  - `tests/sim/BossClashSim.spec.luau`, `tests/sim/BossPartCombatSim.spec.luau`, `tests/sim/BossTimelines.spec.luau` — verify legacy 4-pattern regression on `MonsterId = 102` (B2F) while validating Phase 2 patterns on `100` (`P065`, `P045`, `P041`, `P010`) and `101` (`P065`, `P001_RingDonut`, `P001_Cross`) and per-floor non-empty pattern integrity per design §6.1 #1.

### Out of Scope (Do NOT touch)
- `BossAggroRules.luau`, threat decay/hysteresis, or `Approach` movement — handled in Phase 3 (`TASK-171+`).
- B2F–B13F (`MonsterId = 102..113`) legacy pattern rows (`Id = 9..56` in `BossPatternDataSheet.xlsx`) — keep them 100% intact.
- `MonsterDataSheet.xlsx` (`114`/`115` registration) or `BossPartDataSheet.xlsx`.
- `WildHunter.csv` localization or Studio 3D prefabs / animation asset uploads.
- `docs/HANDOFF.md`.

## 3. Specification & Data Contracts

### 3.1 `SoundDataSheet.xlsx` Additions (Use `openpyxl` + `scripts/sync-content.ps1 -TablesOnly`)
Append 3 rows (never hand-edit `SoundDataSheet.txt`):
| Id | SoundKey | Category | SpatialMode | AssetId | Volume | PlaybackSpeedMin | PlaybackSpeedMax | Looped | Cooldown | MaxConcurrent | Priority | RollOffMinDistance | RollOffMaxDistance | FadeIn | FadeOut | MaxDuration | Enabled | Notes |
|---:|---|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 41 | `BossTelegraphPeak` | `Combat` | `Global2D` | `rbxassetid://9119144736` | 0.9 | 1.32 | 1.38 | 0 | 0.08 | 2 | 86 | 0 | 0 | 0 | 0.08 | 1.2 | 1 | 보스 장판 -0.20s 피크 경고음 (Phase 2) |
| 42 | `BossJumpWave` | `Combat` | `World3D` | `rbxassetid://9125403433` | 0.92 | 1.08 | 1.15 | 0 | 0.15 | 2 | 82 | 18 | 150 | 0 | 0.1 | 2.0 | 1 | 보스 보라색 점프 파동 발사음 (Phase 2) |
| 43 | `BossChargeHum` | `Combat` | `World3D` | `rbxassetid://9119902088` | 0.7 | 0.72 | 0.78 | 0 | 0.2 | 2 | 74 | 16 | 140 | 0.05 | 0.12 | 2.2 | 1 | 보스 강공격 장판 차징 공명음 (Phase 2) |

### 3.2 `BossPatternDataSheet.xlsx` Updates (Keep `102..113` rows `Id = 9..56` intact!)
Add 3 optional columns to the header row: `CastDamageState`, `ActiveDamageState`, `RecoveryDamageState` (blank for legacy `102..113` rows so legacy `Vulnerable` default stays 100% preserved).

Replace `MonsterId = 101` (B1F Rabbit, `Id = 1..3`) and `MonsterId = 100` (Tutorial Buff Chick, `Id = 5..8`) with Phase 2 rows using valid existing Zone 1 `AnimClipName`s (so `AnimationContractRules.spec.luau` stays 100% green):

| Id | MonsterId | PatternCode | Weight | MinRange | MaxRange | TelegraphSec | HitStartSec | HitEndSec | RecoveryEndSec | DamageMult | TargetThreatWeight | TargetDistWeight | AnimClipName | PatternCategory | MoveDist | MoveStartSec | MoveEndSec | TrackStopSec | TelegraphShape | HitboxRange | HitboxWidth | ImpactType | KnockbackDist | LaunchHeight | DownDurationSec | HitstopSec | CameraShakePreset | CooldownSec | MinHpRatio | MaxHpRatio | EnrageWeightMult | RequiredUnbrokenPart | RequiredBrokenPart | WeakenedByBrokenPart | BrokenDamageMult | BrokenRangeMult | CastDamageState | ActiveDamageState | RecoveryDamageState |
|---:|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|---|---:|---:|---:|---:|---|---:|---:|---|---:|---:|---:|---:|---|---:|---:|---:|---:|---|---|---|---|---:|---:|---|---|---|
| 1 | 101 | `P065` | 35 | 0 | 16 | 1.15 | 1.15 | 1.35 | 2.55 | 1.15 | 1.2 | 1.5 | `Boss_AshWyvern_ClawSwipe_01` | `Melee` | 4 | 0.45 | 0.75 | 0.55 | `Cone` | 15 | 110 | `Knockback` | 10 | 0 | 0 | 0.04 | `Medium` | 0 | 0 | 1 | 1 | | | | 1 | 1 | `HyperArmor` | `HyperArmor` | `Vulnerable` |
| 2 | 101 | `P001_RingDonut` | 40 | 0 | 36 | 1.10 | 1.10 | 3.15 | 4.80 | 1.50 | 1.5 | 1.0 | `Boss_AshWyvern_TailSweep_01` | `Combo` | 0 | 1.10 | 3.15 | 0.45 | `Donut` | 38 | 22.5 | `Knockdown` | 16 | 0 | 1.2 | 0.06 | `Heavy` | 4 | 0 | 1 | 1.2 | | | | 1 | 1 | `HyperArmor` | `HyperArmor` | `Vulnerable` |
| 3 | 101 | `P001_Cross` | 25 | 0 | 34 | 1.30 | 1.30 | 1.50 | 2.95 | 1.40 | 1.4 | 1.0 | `Boss_AshWyvern_AshRoarSlam_01` | `AoE` | 0 | 1.30 | 1.50 | 0.55 | `Cross` | 32 | 10 | `Knockdown` | 14 | 0 | 1.1 | 0.06 | `Heavy` | 5 | 0 | 0.85 | 1.3 | | | | 1 | 1 | `HyperArmor` | `HyperArmor` | `Vulnerable` |
| 5 | 100 | `P065` | 35 | 0 | 16 | 1.15 | 1.15 | 1.35 | 2.55 | 1.15 | 1.2 | 1.5 | `Boss_AshWyvern_ClawSwipe_01` | `Melee` | 4 | 0.45 | 0.75 | 0.55 | `Cone` | 15 | 110 | `Knockback` | 10 | 0 | 0 | 0.04 | `Medium` | 0 | 0 | 1 | 1 | | | | 1 | 1 | `HyperArmor` | `HyperArmor` | `Vulnerable` |
| 6 | 100 | `P045` | 25 | 0 | 22 | 1.35 | 1.35 | 1.55 | 2.85 | 1.35 | 1.4 | 1.0 | `Boss_AshWyvern_AshRoarSlam_01` | `AoE` | 0 | 1.35 | 1.55 | 0.65 | `Circle` | 18 | 18 | `Knockdown` | 14 | 0 | 1.2 | 0.06 | `Heavy` | 5 | 0 | 1 | 1.2 | | | | 1 | 1 | `HyperArmor` | `HyperArmor` | `Vulnerable` |
| 7 | 100 | `P041` | 22 | 0 | 22 | 1.10 | 1.10 | 4.30 | 5.95 | 1.55 | 1.6 | 1.0 | `Boss_AshWyvern_TailSweep_01` | `Combo` | 0 | 1.10 | 4.30 | 0.45 | `Cone` | 20 | 120 | `Knockdown` | 16 | 0 | 1.3 | 0.07 | `Heavy` | 6 | 0 | 1 | 1.3 | | | | 1 | 1 | `HyperArmor` | `HyperArmor` | `Vulnerable` |
| 8 | 100 | `P010` | 18 | 0 | 45 | 1.10 | 1.10 | 2.85 | 4.65 | 1.25 | 1.5 | 1.0 | `Boss_AshWyvern_LungingBite_01` | `AoE` | 0 | 1.10 | 2.85 | 0.55 | `ExpandingJumpRing` | 4 | 4.5 | `Knockback` | 12 | 0 | 0 | 0.05 | `Medium` | 7 | 0 | 1 | 1.4 | | | | 1 | 1 | `HyperArmor` | `HyperArmor` | `Vulnerable` |

*(Row `Id = 4` is removed so total rows = 55: 3 for `101`, 4 for `100`, 48 for `102..113`. Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` to regenerate `.txt` files!)*

### 3.3 `DungeonTableLoader.luau` Strict Shape Validation
- Allowed `TELEGRAPH_SHAPES`: `"Circle"`, `"Cone"`, `"Rect"`, `"Line"`, `"Donut"`, `"Cross"`, `"Star"`, `"Pizza"`, `"ExpandingJumpRing"`, plus legacy `"Ring"` (still mapped cleanly in `BossPatternStageRules`).
- When a `BossPatternDataSheet` row supplies a non-empty `TelegraphShape` that is NOT in that list, **reject/skip that row** (do NOT silently fall back to `"Cone"` — enforces design §2.2 "알 수 없는 형상 금지"). If `TelegraphShape` is completely blank on legacy synthetic test rows, preserve existing default `"Cone"`.
- Parse optional `CastDamageState`, `ActiveDamageState`, `RecoveryDamageState` when matching valid `BossDamageState` strings (`Vulnerable`, `HyperArmor`, `SuperArmorHard`, `Invulnerable`, `Reflect`, `GroggyExpose`), leaving `nil` when blank.

### 3.4 `CombatRuntimeAdapter.luau` — `JustDodgeRules` Integration
- Add per-player maps (cleaned up in `resetPlayer` / `PlayerRemoving`):
  - `dodgeSerialByUser: { [number]: number }`
  - `lastJustDodgeSerialByUser: { [number]: number }`
  - Update `iframeByUser[userId]` entry to `{ startAt: number, endAt: number, serial: number }`.
- In `onDodge`: increment `dodgeSerialByUser[userId] = (dodgeSerialByUser[userId] or 0) + 1`, store its `serial` on `iframeByUser[userId]`.
- Export `CombatRuntimeAdapter.resolveIFrameSource(userId: number, now: number): (JustDodgeRules.IFrameSource, number?)`:
  1. `CheatRuntimeAdapter.isTakeZero(userId)` → `"Cheat"`, `nil`
  2. `ccByUser[userId] ~= nil and ccByUser[userId].hasIFrame` → `"Wakeup"`, `nil`
  3. `iframeByUser[userId]` active (`now >= startAt and now < endAt`) → `"DodgeRoll"`, `window.serial`
  4. Otherwise → `"None"`, `nil`.
- Extend `BossImpactInput` with optional `defenseTag: BossPatternStageRules.DefenseTag?` and `BossImpactOutcome` with `justDodged: boolean?`, `triggerBlockableVuln: boolean?`, `nextGauge: number?`.
- In `applyBossImpactToPlayer(player, input)`:
  - Resolve `(iframeSource, dodgeSerial) = resolveIFrameSource(userId, now)`.
  - Evaluate `jd = JustDodgeRules.evaluateJustDodge({ defenseTag = input.defenseTag or "Unblockable", iframeSource = iframeSource, dodgeSerial = dodgeSerial, lastRewardedDodgeSerial = lastJustDodgeSerialByUser[userId], currentGauge = state.combatGauge, gaugeMax = gaugeMax })`.
  - Pass `targetHasIFrame = jd.evaded` into `CombatCcRules.applyImpact` *(so `"Jump"` ignores `DodgeRoll` i-frame and still hits rolling players, while `"Wakeup"` and `"Cheat"` still evade!)*.
  - When `jd.triggeredJustDodge`:
    - Update `lastJustDodgeSerialByUser[userId] = jd.nextLastRewardedDodgeSerial`.
    - If `jd.gaugeGain > 0`: update `state.combatGauge = jd.nextGauge`.
  - Include `justDodged = jd.triggeredJustDodge`, `triggerBlockableVuln = jd.triggerBlockableVuln`, `nextGauge = if jd.gaugeGain > 0 then jd.nextGauge else nil` in both the `ccEvent:FireClient` payload and the returned `BossImpactOutcome`.

### 3.5 `DungeonRuntimeAdapter.luau` — Multi-Stage, Hazard World, & `JustDodge` Vulnerability
Add per-`FloorVisual` fields (all cleaned up on floor teardown / `BossReset` / `BossRespawned`):
- `activePlan: BossMultiStageRules.CastPlan?`
- `spawnedStageIds: { [number]: boolean }`
- `firedStageIds: { [number]: boolean }`
- `hazardWorld: BossHazardRules.HazardWorld` (initialized with `BossHazardRules.createWorld(0)`)
- `bossVulnUntil: number` (default `0`, `os.clock()` / `GetServerTimeNow()` consistent)
- `tutorialP045Used: boolean` (reset to `false` on `BossReset` / `BossRespawned` / boss death)
- `prevPlayerPosByUser: { [number]: { x: number, z: number } }`

Lifecycle contract:
1. **`PatternStarted`**:
   - If `BossMultiStageRules.isPhase2Pattern(patternCode)`:
     - Resolve arena geometry (`arenaShape = floorCfg.arenaShape`, `arenaRadius = if runtime.isTutorial then TutorialRules.ARENA_RADIUS else floorCfg.bossArenaDiameter * 0.5`, `arenaCenterX = visual.layout.bossArenaCenter.x`, `arenaCenterZ = visual.layout.bossArenaCenter.z`).
     - Compute `isTutorialFirstCast = (runtime.isTutorial == true and patternCode == "P045" and not visual.tutorialP045Used)`. If true, mark `visual.tutorialP045Used = true`.
     - Call `BossMultiStageRules.buildCastPlan(patternCode, ...)` with `baseDamage = bossMonster.baseDamage * (if boss.isEnraged then boss.enrageDamageMult else 1)`.
     - Store `visual.activePlan = plan`, clear `spawnedStageIds` / `firedStageIds`, set `visual.activeStage = nil` (Phase 2 uses `activePlan`, never dual-fires through legacy `activeStage`!).
     - Spawn any stage with `now >= stage.startServerTime` immediately via `Present.sendStage(visual, "Spawn", bp.stage, nil)` (marking `spawnedStageIds[bp.stageId] = true`).
   - Else (legacy patterns on `102..113`): keep existing `visual.activeStage` path untouched!
2. **`stepStage` (each server tick)**:
   - Always step `visual.hazardWorld`:
     - Build `PlayerPointSample` array for living non-cage-carrying `encounterParticipants` using `prevPlayerPosByUser` and `footY = root.Position.Y - humanoid.HipHeight - root.Size.Y * 0.5`. Update `prevPlayerPosByUser`.
     - Run `visual.hazardWorld, hitEvents = BossHazardRules.step(visual.hazardWorld, nowServer, dt, samples)`.
     - For each `hitEvent`, route damage through `CombatRuntimeAdapter.applyBossImpactToPlayer` with `defenseTag = hitEvent.defenseTag` (applying `TutorialRules.BOSS_DAMAGE_MULT` on Tutorial, updating `visual.bossVulnUntil` if `outcome.triggerBlockableVuln`).
   - When `visual.activePlan ~= nil`:
     - If boss dropped pattern or `resetSeq` changed: cancel unfired plan stages (`Cancel` packet for each spawned unfired stage), call `BossHazardRules.cancelUnfired(visual.hazardWorld, castId)` *(preserving `persistOnCancel = true` residual zones!)*, clear `visual.activePlan = nil`.
     - Check mid-cast part breaks via `BossMultiStageRules.filterStagesForBrokenParts(plan, brokenParts, nowServer)`: for every removed `stageId`, if already spawned, send `"Cancel"` packet with `{ castId, stageId, resetSeq }` so Stage 2 Donut vanishes cleanly the instant `Tail` breaks!
     - For each blueprint `bp` in `plan.stages`:
       - If not `spawnedStageIds[bp.stageId]` and `nowServer >= bp.stage.startServerTime`: refresh `bp.stage` aim toward target, send `"Spawn"`, mark spawned.
       - If spawned and not `bp.stage.locked`: run `BossPatternStageRules.updateAimBeforeLock`; send `"Lock"` on lock or `"SnapshotSync"` on aim drift.
       - If not `firedStageIds[bp.stageId]` and `nowServer >= bp.stage.hitStartServerTime`:
         - Force-lock if still unlocked; mark `firedStageIds[bp.stageId] = true`.
         - If `bp.spawnsHazardSpec ~= nil`:
           - Reserve via `BossHazardRules.reserveGroup(visual.hazardWorld, { bp.spawnsHazardSpec })`.
           - If reserved, broadcast a hazard packet (`Spawn` with `stageId = 1000 + hazardId`, `isHazard = true`, `isResidual = (spec.hitMode == "Periodic")`, `ringStartR = spec.ringStartR`, `ringSpeed = spec.ringSpeed`, `ringMaxR = spec.ringMaxR`, `hitStartServerTime = spec.hitStartTime`, `hitEndServerTime = spec.expiresAt`) so the client animates `ExpandingJumpRing` / `ResidualZone`!
         - Else (`Instant`): evaluate living non-cage-carrying `encounterParticipants` against `bp.stage` via `BossPatternStageRules.isPointInGeometry` and route through `applyBossImpactToPlayer` with `defenseTag = bp.stage.defenseTag` (refreshing `visual.bossVulnUntil` when `outcome.triggerBlockableVuln == true`).
       - If `firedStageIds[bp.stageId]` and `nowServer >= bp.stage.hitEndServerTime` and not already ended: send `"End"` packet.
3. **`BossHitStart` / `BossHitEnd` / `BossTrackStop` events**:
   - When `visual.activePlan ~= nil`, skip legacy `damageStage` / `closeStage` so Phase 2 multi-stage casts NEVER double-hit!
4. **`BossReset` / `BossRespawned` / Boss Death**:
   - Call `BossHazardRules.resetForEncounter(visual.hazardWorld, runtime.bossResetSeq)`, clear `activePlan`, `bossVulnUntil = 0`, `tutorialP045Used = false`, `prevPlayerPosByUser`.
5. **Boss Hit Vulnerability Multiplier (`applyPlayerBossHit`)**:
   - Before calling `DungeonRuntimeDomain.applyPlayerBossHit`, compute `isGroggy = (BossCombatFSM.resolveDamageState(runtime.boss) == "GroggyExpose")`, compute `combined = JustDodgeRules.resolveBossDamageMult(visual.bossVulnUntil, Workspace:GetServerTimeNow(), isGroggy)`, and multiply `command.damage` by the incremental factor `combined / (if isGroggy then JustDodgeRules.GROGGY_DAMAGE_MULT else 1.0)` (so `Blockable` JustDodge adds `+10%`, never double-multiplies `GroggyExpose`, and stays capped at `1.375x`).

### 3.6 `BossTelegraphController.luau` & `CombatController.client.luau`
- In `BossTelegraphController.luau`:
  - Add optional fields on `Record`: `hitMode`, `isResidual`, `ringStartR`, `ringSpeed`, `ringMaxR`, `jumpWavePlayed`, `defenseTag`.
  - When `packet.kind == "Spawn"` for a non-residual heavy pattern (`P045`/`P041`/`P010`/`P001_RingDonut`/`P001_Cross`), play `SoundManager.playCue("BossChargeHum")`.
  - For `ExpandingJumpRing` (`hitMode == "Swept"` with `ringSpeed > 0`):
    - Before `hitStartServerTime`: show telegraph ring at `ringStartR` with normal 0→1 countdown fill + `-0.20s` peak flash.
    - Once `now >= hitStartServerTime`: play `SoundManager.playCue("BossJumpWave")` once, then each `RenderStepped` update ring inner/outer radius to `math.min(ringMaxR, ringStartR + ringSpeed * (now - hitStartServerTime))` (`± thickness * 0.5`) with purple Neon rim & `↑` markers until `now > hitEndServerTime`.
  - For `Periodic` residual zones (`isResidual == true`): render translucent footprint + Neon rim until `hitEndServerTime` without triggering peak flash or detonation burst; keep Layer 1–2 at 100% under `ReducedVfx`.
  - `BossTelegraphPeak` now hits the real `SoundDataSheet` row (`Id = 41`) cleanly!
- In `CombatController.client.luau`:
  - In `onCcEvent`: when `body.evaded == true` and `body.justDodged == true`, play `VfxManager.playAt("VFX_JustDodge_Flash", root.CFrame)`, highlight popup in amber when `body.triggerBlockableVuln == true` (cyan otherwise), and sync local `combatState.combatGauge` from finite `body.nextGauge` so the HUD gauge updates immediately.

## 4. Acceptance Criteria (Automated Tests + Pending User Studio Check)
- [ ] `scripts/sync-content.ps1 -TablesOnly` exits `0` with zero Excel/TXT drift.
- [ ] `tests/unit/SoundTableLoader.spec.luau` verifies `BossTelegraphPeak`, `BossJumpWave`, `BossChargeHum`.
- [ ] `tests/unit/DungeonTableLoader.spec.luau` verifies all 9 shapes, rejects unknown `TelegraphShape` (no silent `"Cone"` fallback), and parses optional `CastDamageState`/`ActiveDamageState`/`RecoveryDamageState`.
- [ ] `tests/sim/BossClashSim.spec.luau`, `BossPartCombatSim.spec.luau`, `BossTimelines.spec.luau`, `AnimationContractRules.spec.luau`, `BossPatternStageRules.spec.luau` verify legacy 4-pattern compatibility on `102`, Phase 2 rows on `100` & `101`, and per-floor non-empty pattern integrity.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content checks + all `lune` tests).
- [ ] **Pending User Studio Check (Phase 2 Gate)**:
  1. Tutorial Buff Chick (`100`): verify `P065` Cone, first `P045` orange `Blockable` slam (no residual / no knockdown) vs 2nd `P045` (leaves glowing residual zone + knockdown), `P041` 3-hit rhythm (only 3rd hit knocks down), and `P010` purple expanding jump ring (roll fails to evade, `Space` jump clears cleanly, `BossJumpWave` plays).
  2. B1F Rabbit (`101`): verify `P001_RingDonut` (Circle → Donut with no `r=21` blindspot; breaking Tail mid-cast cancels Stage 2 Donut cleanly), `P001_Cross` after `<85% HP`, and basic Greatsword Charge3 counter window after recovery/stun.
  3. Just Dodge: verify dodging `P045` orange slam during roll i-frame grants `+15` gauge once, triggers `VFX_JustDodge_Flash`, and applies `+10%` boss damage for `3.0s`.

## 5. Handoff Prompt (Copy & Paste into Cursor)
> **Recommended Cursor Model**: **`Claude Sonnet 5.5`** *(cross-system server/client sync, combat i-frame authority, multi-stage hazard lifecycle, and Excel content pipeline)*
```text
Read docs/tasks/TASK-170.md (requires TASK-169 complete) and implement strictly within its Scope & Files and Data Contracts.
Follow AGENTS.md: never hand-edit generated .txt files (edit SoundDataSheet.xlsx and BossPatternDataSheet.xlsx via Python openpyxl, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`).
Do NOT modify anything listed under Out of Scope (especially do not touch B2F-B13F legacy pattern rows Id 9..56, BossAggroRules, WildHunter.csv, or docs/HANDOFF.md).
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-170.md` to `DONE` (with pass totals). Report changed files, exit code, test totals, and the concise Studio playtest checklist for the user.
```
