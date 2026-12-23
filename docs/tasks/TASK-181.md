# TASK-181: Phase 4C Studio Playtest Fixes + Phase 4D End-to-End Wiring (B10F Rhino `110`, B11F Bear `111`, B12F Dragon `112`)

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity **`Gemini Neon`** *(cross-system server/client sync, clock-alignment bug fixes, server containment authority, Phase 4D gimmick wiring, and Excel/CSV content pipeline per `AGENTS.md`)*
- **Depends On**: `TASK-179`, `TASK-180` (`DONE`)
- **Status**: DONE (`verify.ps1` exit 0; 997/997 tests, 107 files; Studio playtest pending)
- **Pillar**: BossAction

## 1. Goal
Fix all 4 **Phase 4C Studio Playtest** bugs reported by the user and complete **Phase 4D** end-to-end wiring for B10F–B12F:
### A. Phase 4C Studio Playtest Fixes
1. **B8F Tiger `P046` Reflect Damage Not Triggering**:
   - **Root Cause**: `CombatRuntimeAdapter.onHitBoss` stamps `attackStartedAt` on `os.clock()`, while `DungeonRuntimeAdapter` wrote `Workspace:GetServerTimeNow()` (`~1.79e9`) into `runtime.boss.reflectStartedAt`, making `attackStartedAt < reflectStartedAt` always `true`.
   - **Fix**: Convert `reflectWindowStartAt` to `os.clock()` (`reflectWindowStartClock`) before setting `runtime.boss.reflectStartedAt`, spawn a visible translucent white sphere `BossReflectShield` around the boss for the full `4.0s` reflect window, and send `ReflectHit` SFX/VFX feedback to the attacker when reflected damage triggers.
2. **B8F Tiger `P059` Only Fired Once & Never Reappeared**:
   - **Root Cause**: `DungeonRuntimeDomain` tracked `isBackToBackDowntimeBlocked` against `lastMajorPatternCode`, which `P065` never clears, permanently pinning `"P046"` and locking out both `P059` and `P046`.
   - **Fix**: Track `lastPatternCode` on `FloorRuntimeState` (updated on every cast including `P065`) and evaluate `isBackToBackDowntimeBlocked(nextFloor.lastPatternCode, candidate.patternCode)` so `P046 -> P059` (and `P034 -> P014`) is blocked back-to-back but cleanly unlocks after one intervening `P065`.
3. **B9F Lion `P044` Flank Clone Not Visible**:
   - **Fix**: Spawn a visible 3D translucent crimson/violet `BossShadowClone` model (torso, neon head, base aura ring, stud-sized `"분신"` `BillboardGui`) at `plan.cloneOrigin`, orienting it toward the snipe target during `aimPlanStage` until cast end/cancel.
4. **B9F Lion `P054` Stone Prison Escapable Without Breaking Weak Wall**:
   - **Root Cause**: Wall part size `Vector3.new(3.2, 8.5, 6.2)` oriented with `CFrame.lookAt` put `3.2` along the tangent of a `radius = 9.0` octagon (side `7.46`), leaving `3.8+` stud gaps between all 8 pillars.
   - **Fix**: Change wall dimensions to `Vector3.new(8.2, 14.0, 2.8)` (zero tangential gap + blocks jumping over) and add server-authoritative soft containment inside `stepStonePrisons` while the prison is unbroken.

### B. Phase 4D End-to-End Wiring (B10F–B12F)
1. Replace `110` (B10F Lava Rhino: `P065`, `P062`, `P038`), `111` (B11F Flame Bear: `P065`, `P028`, `P032`), and `112` (B12F Flame Dragon: `P065`, `P034`, `P008`, `P014`) in `BossPatternDataSheet.xlsx` (`45` rows total; `113` B13F keeps legacy 4-move regression) and add 9 EN/KO keys to `WildHunter.csv` + sync via `scripts/sync-content.ps1`.
2. Wire `P062` V-Safe `Pizza` (preserve inward angle in `aimPlanStage`), `P038` & `P014` cyan `SafeDome` 3D shield + `isInsideSafeDome` blast protection, `P028` `ChainTether` 3D beam (`PlayerLink` / Solo `BossTether`) + expiry penalties, `P032` 3-corridor boomerang aim preservation, `P034` `WhiteSpear` `6 * N` hit-count barrier (`ProximityPrompt` + cleave + boss-swing hits → blast cancel + `3.0s` `GroggyExpose`), and `P008` Red (`LookAway`) / Blue (`LookAt`) gaze check into `DungeonRuntimeAdapter.luau`.
3. Wire Phase 4D VFX presets (`VFX_Boss_ChainTether`, `VFX_Boss_SpearBarrier`, `VFX_Boss_GazeFlash`, `VFX_Boss_SafeDome`) and 6 HUD callouts into `VfxManager.luau`, `BossTelegraphController.luau`, and `DungeonHudController.client.luau`.

## 2. Scope & Files
### Modify
- `src/ReplicatedStorage/Shared/Table/BossPatternDataSheet.xlsx` *(regenerates `.txt`)*
- `src/localization/WildHunter.csv` *(regenerates `WildHunter.rojo.csv` & `LocalizationKeys.luau`)*
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/VfxManager.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau`
- Tests: `DungeonTableLoader.spec.luau`, `AnimationContractRules.spec.luau`, `BossPatternStageRules.spec.luau`, `DungeonRuntimeDomain.spec.luau`, `BossClashSim.spec.luau`, `BossPartCombatSim.spec.luau`, `BossTimelines.spec.luau`.

## 3. Acceptance Criteria
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` exits `0`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.
- [ ] **Pending User Studio Check (Phase 4C Re-verify + Phase 4D Gate)**:
  1. **B8F Tiger (`108`) Re-verify**: Attacking during `P046` white dome reflects damage back onto the player with clash feedback; `P059` (inner → donut → staggered 3rd slam) repeats across multiple cycles after intervening `P065` casts.
  2. **B9F Lion (`109`) Re-verify**: `P044` spawns a visible crimson `"분신"` shadow clone on the flank aimed at the target; `P054` stone prison seals the player in completely until the glowing cyan `"약점 벽"` is broken.
  3. **B10F Rhino (`110`)**: `P062` opens an inward V-safe wedge; `P038` spawns a cyan `"안전 돔"` blocking both sweep cones.
  4. **B11F Bear (`111`)**: `P028` links Solo player to boss (`보스 사슬! 보스 가까이 붙으세요!`) or 2P players together (`사슬 연결! 동료와 멀어지세요!`) with an orange beam; `P032` fires 3 boomerang corridors and returns after `2.0s`.
  5. **B12F Dragon (`112`)**: `P034` spawns `"흰색 창 (0/6)"` (`6 * N`) that cancels the wipe blast and opens a `3.0s` groggy window when shattered; `P008` alternates Red (`붉은 시선! 보스를 등지세요!`) and Blue (`푸른 시선! 보스를 바라보세요!`) gaze checks; `P014` spawns `"안전 돔"` blocking the `4.5s` wipe breath (never immediately after `P034`).
