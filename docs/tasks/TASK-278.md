# TASK-278: G02 Ego Mirror Server Authority, Combat Integration & Party Sync

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon` *(cross-system server/domain authority, BossCombatFSM knockdown integration, simultaneous Tail-break vs Mirror-shatter race guards, BossGimmickTarget melee routing, party sync, and full cancellation/cleanup)*
- **Fallback Escalation**: Owned directly by Antigravity (`Gemini Neon`).
- **Status**: DONE (BossGymComedy 28/28, full verification 1298/1298 across 130 files, exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Integrate **G02: Ego Mirror** end-to-end on the server across `BossCombatFSM`, `DungeonRuntimeDomain`, and `DungeonRuntimeAdapter` so B13 Polar Bear (`113`) and B15 Cute Pomeranian (`115`) trigger, run to, and flex at the `EgoMirror` with server-authoritative mirror hits, Tail-only `3x` part-break accumulation, strict Tail-vs-Mirror mutual exclusion, party sync, and complete cleanup on death/timeout/reset.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossCombatFSM.luau` *(add pure `applyComedyKnockdown(state, durationSec)` entering `KnockedDown` + `GroggyExpose` without consuming knockdown threshold buildup)*
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` *(track `bossEncounterElapsedSec`, `comedyScheduler`, `activeComedy`, `comedySeq`; evaluate G02 strictly after signature slots & B15 `P035` reservation; apply Tail-only `3x` `partBreakDamage` during `Flexing`; expose `applyComedyMirrorHit`; cancel cleanly on Tail break, stun/knockdown, boss kill, timeout, or reset)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(clone `ServerStorage.Prefabs.GymProps.EgoMirror` with whitebox fallback, tag `BossGimmickTarget`, route `applyMeleeGimmickHits`, pass arena doorways/braziers/hazards into `stepFloor`, drive G02 locomotion & looped `Boss_Gym_Intro_Flex` / `ShockFreeze`, broadcast G02 packets & `DungeonStateSync` snapshot, clean up on all reset/cancel paths)*
- `tests/unit/BossGymComedyDomain.spec.luau` *(NEW — deterministic Lune server-authority integration tests covering B13/B15 priority, Tail-only 3x break, Tail-vs-Mirror race exclusion, single-shatter confirmation, party HP scaling, and reset/timeout/death cleanup)*

### Out of Scope (Do NOT touch)
- Client HUD callouts, localization (`WildHunter.csv`), sparkle/heart/shard VFX, and SFX (`SoundDataSheet.xlsx`) (`TASK-279`, owned by Cursor `Grok 4.7 High`)
- `BossGymComedyRules.luau` or `ConstDataSheet.xlsx` (`TASK-277` already DONE)
- Any lobby / Pen / CompanionGradeVisual / Environment files
- `default.project.json` or `PrefabRegistry.luau`

## 3. Reference
- Pure rules & types: `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` (`TASK-277`)
- Studio prefab contract: `docs/tasks/TASK-276.md` (`ServerStorage.Prefabs.GymProps.EgoMirror`, bottom-center floor pivot, glass front `-Z`, `Hitbox` PrimaryPart `CanQuery=true`, `UI_Overhead`, `VFX_Origin`)
- Design rules: `docs/BOSS_GYM_COMEDY_PLAN.md` (Section 2, Section 3 `G02`, Section 6 `구현 시 지킬 사항`)

## 4. Specification & Data Contracts
- **Server Authority & Single-Resolution Rules**:
  1. `DungeonRuntimeDomain` evaluates comedy selection in `Idle` strictly AFTER `BossSignatureBudgetRules.peekReadySlot` and respects B15 `P035` reservation (`HP <= 0.30`).
  2. `applyBossHit` multiplies ONLY `partBreakDamage` by `g02TailBreakMult` (`3.0`) when `partId == "Tail"` during `Flexing` with an unbroken tail; `damage` (HP) stays `1.0x`.
  3. If `brokenPartId == "Tail"` occurs during G02 (including `ShockFreeze`), `onBossTailBroken` immediately cancels G02 without awarding mirror knockdown; same-swing `applyMeleeGimmickHits` sees `activeComedy == nil` and cannot shatter the mirror.
  4. `applyComedyMirrorHit` confirms mirror shatter at most once (`ShockFreeze` `0.55s` -> `BossCombatFSM.applyComedyKnockdown` for `5.5s` with `GroggyExpose`).
  5. Boss death, encounter timeout, player leave reset, or instance release destroys the mirror model and resets `comedyScheduler` / `activeComedy` / `bossEncounterElapsedSec`.
- **Server -> Client Packet Contract (for `TASK-279`)**:
  - `G02MirrorSpawn`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX, originZ, floorY, mirrorScale, showTailHint }`
  - `G02MirrorFlexStart`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX, originZ, floorY, showTailHint }`
  - `G02MirrorFlexBeat`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX, originZ, floorY, beatCount }`
  - `G02MirrorShatter`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX, originZ, floorY, mirrorScale }`
  - `G02MirrorEnd`: `{ kind, resetSeq, castId, stageId = 0, seq = instanceId, originX, originZ, floorY, reason }`
  - `DungeonStateSync` `boss.comedy`: `{ patternId = "G02", subPhase, instanceId, mirrorHp, mirrorMaxHp, showTailHint }?`

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/BossGymComedyDomain.spec.luau` passes all server-authority, race-guard, party-scaling, and cleanup cases.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).
- [ ] Zero Roblox engine globals inside `BossCombatFSM.luau` or `DungeonRuntimeDomain.luau`.

## 6. Handoff Prompt (Copy & Paste)
> Executed directly by Antigravity (`Gemini Neon`) in this session.
