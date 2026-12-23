# TASK-185: Melee-Only Boss Gimmick Authority, ProximityPrompt Removal & Package A (60 FPS Client Motion + Clone Trail/Ready-Pose)

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity **`Gemini Neon`** *(cross-system server/client combat authority refactor, melee gimmick dispatch across `CombatController`/`CombatRuntimeAdapter`/`DungeonRuntimeAdapter`, and Package A 60 FPS server→client motion migration per `AGENTS.md`)*
- **Depends On**: `TASK-184` (`DONE`)
- **Status**: DONE (`verify.ps1` exit 0; 1005/1005 tests, 108 files; Studio playtest pending)
- **Pillar**: BossAction

## 1. Goal
Complete the server/client authority and 60 FPS motion upgrades unlocked by `TASK-184`:
1. **Melee-Only Boss Gimmick Authority (`P051`, `P054`, `P034`)**:
   - Remove `ProximityPrompt` from all 3 combat gimmick objects (`CleanseFlower`, `StonePrison` WeakWall, `WhiteSpearBarrier`) while preserving non-gimmick prompts (Shrine, Boss Gate, Lobby Portal).
   - Tag all 3 gimmick models with `"BossGimmickTarget"` (`GimmickKind` attribute) so `CombatController.client.luau` dispatches melee swings (`HitMobs`) when striking gimmick objects in boss arenas without field mobs, and sends facing (`dirX`, `dirZ`) on `HitBoss`.
   - Route both `CombatRuntimeAdapter.onHitMobs` and `CombatRuntimeAdapter.onHitBoss` through unified server-authoritative `Present.applyMeleeGimmickHits` in `DungeonRuntimeAdapter.luau`, using `BossGimmickRules.isTargetInAttackArc` (arc + close-radius check) and `BossGimmickRules.resolveSpearHitWeight(weaponType, moveSlot)` (`1..4` weighted hits so Greatsword/Hammer/Staff can clear `P034` solo cleanly).
   - Emit `"GimmickHitFx"` packets on confirmed melee gimmick hits so clients play `VFX_Boss_GimmickHit` + crisp hit audio.
2. **Package A — 60 FPS Server→Client Motion Migration & Clone Visuals**:
   - **Boss Clones (`P044`, `P061`)**: Attach `CloneDashTrail` (`Trail` + top/bottom `Attachment`s) and `CloneSpawnAt` attribute on `buildBossCloneModel`; animate pre-dash crouched sway via `BossGimmickRules.computeCloneReadyPose` at 60 FPS and toggle `CloneDashTrail.Enabled` during the dash in `BossTelegraphController.luau`.
   - **Tracking Dumbbells (`P058`) & Cross Boomerangs (`P031`)**: Replace 10 Hz server `model:PivotTo` traffic with `"BossSmoothMover"` tag + velocity/position attributes; interpolate position and spin smoothly at 60 FPS on clients while the server remains 100% authoritative for collisions and damage.
   - **Frost Shrink Ring (`P025`)**: Replace 48 server-updated `Part`s (10 Hz `Size`/`CFrame` churn) with a single `"BossFrostShrinkRing"` anchor `Model`; render all 24 ring + 24 outer ice segments locally on clients at 60 FPS using `BossGimmickRules.computeShrinkSafeRadius` (exact match with server tick judgment).
   - **Chain Tether (`P028`)**: Tag `BossChainTetherBeam` with `"BossChainTether"` and endpoint attributes; update beam endpoints at 60 FPS on clients instead of 10 Hz server `CFrame` updates.

## 2. Scope & Files
### Modify
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau`
- `tests/unit/BossGimmickRules.spec.luau` *(add melee-gimmick arc & 4-weapon solo spear clear scenarios)*

### Out of Scope
- Excel/CSV data tables, `VfxContractRules.luau`, `BossMultiStageRules.luau`, `BossHazardRules.luau`, `DungeonRuntimeDomain.luau`, and non-gimmick `ProximityPrompt`s (Shrine / Boss Gate / Lobby Portal).

## 3. Acceptance Criteria
- [x] Zero `ProximityPrompt` instances on `CleanseFlower`, `StonePrison`, or `WhiteSpearBarrier`.
- [x] All 3 combat gimmicks respond exclusively to melee attacks validated server-side via `BossGimmickRules.isTargetInAttackArc` (and `resolveSpearHitWeight` for `P034`), emitting `GimmickHitFx` (`VFX_Boss_GimmickHit`).
- [x] Clones show crouched ready-pose sway before dashing and neon `CloneDashTrail` during the dash; Tracking Dumbbells, Cross Boomerangs, Frost Shrink Ring, and Chain Tether render at 60 FPS on clients with zero leftover instances on cancel/reset/leave.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.
- [ ] **Pending User Studio Check**:
  1. **Melee-Only Gimmicks (`P051`, `P054`, `P034`)**: No `E` prompt appears on Cleanse Flower, Stone Prison weak wall, or White Spear; weapon swings toward them trigger `VFX_Boss_GimmickHit` sparks + HP/hit reduction; swinging away from the Stone Prison weak wall misses; Greatsword/Hammer/Staff `P034` hits count for `2..4` hits.
  2. **60 FPS Motion & Clone Visuals**: Clones sway crouched before dashing and leave a bright neon trail while lunging (`P044`, `P061`); `P058` Tracking Dumbbells, `P031` Cross Boomerangs, `P025` Frost Shrink Ring, and `P028` Chain Tether move smoothly at 60 FPS with zero stutter.
  3. **Reset / Wipe / Leave Cleanup**: Dying, resetting, or leaving leaves `0` leftover frost shrink parts, smooth movers, chain beams, or clone trails.
