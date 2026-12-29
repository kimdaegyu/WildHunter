# TASK-247: Boss Combat Redesign v3.2 Phase 2 — Signature Bug/Math Fixes, Failure-Cost Tuning & 38 Boss SFX Key Registration

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (verify.ps1 exit 0; 1178/1178 tests, 125 files)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Fix the signature pattern bugs, math/escape-window flaws, and failure-cost imbalances identified in [BOSS_COMBAT_REDESIGN_V3.md](../BOSS_COMBAT_REDESIGN_V3.md) §3.2 & §6 (v3.2), and register all 38 new Boss SFX keys (`Id 54..91`: 22 combat/signature cues + 16 per-boss roar keys) in `SoundDataSheet.xlsx` with exact timing/once-per-stage playback hooks.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossGimmickRules.luau`
- `src/ReplicatedStorage/Shared/Rules/BossMultiStageRules.luau`
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx` *(then run `scripts/sync-content.ps1 -TablesOnly` to regenerate `.txt`)*
- `src/ReplicatedStorage/Shared/Table/BossPatternDataSheet.xlsx` *(only if `P046` timing/state columns need updating to match single-sequence reflect+exhausted; run `scripts/sync-content.ps1 -TablesOnly`)*
- `tests/unit/BossGimmickRules.spec.luau`
- `tests/unit/BossMultiStageRules.spec.luau`
- `tests/sim/BossPhase4BSim.spec.luau`, `BossPhase4CSim.spec.luau`, `BossPhase4DSim.spec.luau`, `BossPhase5Sim.spec.luau` *(update assertions that explicitly tested pre-v3.2 P025 instant donut / P058 weaken mult / P046 timing, and add new v3.2 regression tests)*
- `tests/unit/BossRedesignPhase2.spec.luau` *(new focused spec covering every item in §3 below + all 38 SFX keys in `SoundDataSheet.txt`)*

### Out of Scope (Do NOT touch)
- Do NOT touch `BossNeutralHabitRules.luau` or `N01`–`N10` neutral builders (completed in `TASK-246`).
- Do NOT remove red ground telegraphs or build 3D Diegetic VFX / 2D HUD overlays in `BossTelegraphController.luau` or `Client/UI/` (belongs to Phase 3 / `TASK-248` Codex).
- Do NOT edit Mixamo `.fbx` files, `Boss.model.json`, or `scripts/studio/` (belongs to Phase 4 / `TASK-249`).
- Do NOT hand-edit generated `.txt` files; always edit `.xlsx` and run `scripts/sync-content.ps1 -TablesOnly`.

## 3. Specification & Data Contracts

### 3.1 Signature Bug Fixes & Escape-Window Math Corrections (v3.2 §3.2)
1. **B8F Tiger `P046` (Single-Sequence 4.0s Direction-Locked Reflect + 2.0s Exhausted, Fix Stuck-Reflect Bug)**:
   - Unify reflect into a **single reserved boss cast** (`cast -> 4.0s Reflect with facing locked so hunters can circle behind and pre-charge -> 2.0s Exhausted/Vulnerable recovery`).
   - Do NOT allow the boss to start other attacks while `P046` reflect is active: extend `P046` pattern `hitStartSec = 0.95`, `hitEndSec = 4.95`, `recoveryEndSec = 6.95` (4.0s active reflect + 2.0s exhausted `Vulnerable` recovery).
   - Fix permanent-reflect bug in `DungeonRuntimeAdapter`: ensure `runtime.boss.reflectActive = false`, `runtime.boss.reflectStartedAt = nil`, `visual.reflectWindowStartAt = nil`, `visual.reflectWindowEndAt = nil`, and `Present.clearReflectShield(visual)` ALWAYS run on pattern completion, expiry, cancel, Stun, Knockdown, PartBreak, Dead, or Reset — and never re-arm if cancelled mid-cast.
   - Preserve existing immunity for multi-hit attacks started before `reflectStartedAt` and once-per-`attackSerial` reflect cap.
2. **B7F Bull `P058` vs B13F Polar Bear `P031` Weaken Constant Split & Damage Reduction**:
   - Split the shared weaken multiplier constant in `BossGimmickRules`:
     - `BossGimmickRules.P058_WEAKEN_DAMAGE_MULT = 1.50` (`+50%` damage taken for `10.0s` on B7F Bull pillar crash)
     - `BossGimmickRules.P031_WEAKEN_DAMAGE_MULT = 1.20` (`+20%` damage taken for `8.0s` on B13F Polar Bear boomerang clash)
     - Update `BossGimmickRules.resolveBossWeakenMult(weakenUntil, now, multOverride?)` so `DungeonRuntimeAdapter` tracks `visual.bossWeakenMult` per floor (`1.50` for B7F, `1.20` for B13F) instead of sharing `1.20`.
   - Lower `P058_DUMBBELL_MAX_HP_RATIO` from `0.50` to mid-tier heavy damage (`0.28`, or fixed `ctx.baseDamage * 1.40` without `MaxHpRatio` bypass) so missing the dumbbell is punished primarily by losing the `+50%` weaken window rather than losing half HP.
   - Cap stacked damage multiplier (`JustDodge/Groggy` × `Weaken`) via a pure helper `BossGimmickRules.resolveCombinedVulnerabilityMult(justDodgeGroggyMult, weakenMult)` returning `math.max(justDodgeGroggyMult, weakenMult)` (highest bonus wins — prevents `2.0625x` multiplicative runaway).
3. **B14F Glacier Mammoth `P025` (Remove Invisible Instant Donut — Match 3D Wall = Hitbox 100%)**:
   - In `BossMultiStageRules.buildP025`, remove the invisible `1.80s` instant `Donut(inner=20, outer=75)` damage hit that struck players standing safely inside the shrinking frost wall.
   - Keep `P025` as a pure frost-shrink activator (`frostShrinkStartServerTime = startTime + 1.40`) where outer damage is strictly governed by the live shrinking radius in `BossGimmickRules.evaluateFrostShrink`.
   - Guarantee minimum inner safe radius `>= 22.0` (`P025_MIN_SAFE_RADIUS = 22.0`) so Mammoth (`1.5x`) + hunter still have lateral dodge room.
4. **B15F Pomeranian `P035` (Separate Beam Bait vs Escape `>= 0.80s` & End Beam Damage Before Jump Wave)**:
   - In `BossMultiStageRules.buildP035`: give `>= 0.80s` escape margin between `lockAtServerTime` and `hitStartServerTime` for the width-24 beam (basic walk speed `20.8` needs `0.58s` to clear 12 studs).
   - End Stage 1 beam damage cleanly (`stage1.hitEndServerTime <= stage2.hitStartServerTime - 0.15`) before Stage 2 expanding jump ring hits, eliminating beam-into-wave guaranteed multi-tick instant death.
   - Lower Stage 2 jump wave `damageRatio` from `0.60` to `0.35` (late heavy) so one mistake does not chain-wipe from full HP.
5. **B3F Wolf `P047` (Wave 2–3 Individual Telegraph Floor `>= 0.90s`)**:
   - In `BossMultiStageRules.buildP047`, ensure waves 2 and 3 begin telegraphing at least `0.90s` before their respective `hitStartServerTime` even under `speedMult = 1.15` (so players can read the next raised foot before committing attacks).
6. **B2F Fox `P015` (2 Bursts Default, Cap 3)**:
   - In `BossMultiStageRules.buildP015`, start with `2` bursts (max `3` when enraged) with `1.15s` interval and `2.95s` final recovery, deduping overlapping hits per tick.
7. **B5F Crocodile `P042` (Permanent Until Encounter End + 4–6 Cap + Separate `2.0s` Bait / `1.5s` Escape)**:
   - Separate outer bait window (`2.0s` tracking) from post-lock escape window (`1.5s` locked before impact, so `radius = 24` is safely walkable at `20.8` studs/s).
   - Keep spawned `P042_Poison` hazards active until encounter reset/clear/wipe (`expiresAt = startTime + 300`, cleared on boss death/reset), enforcing a **cap of 6 active poison pools** (evicting the oldest pool first when exceeded, or if a new pool blocks arena center/spawn return).
8. **B6F Gorilla `P056` & B12F Magma Dragon `P014` (Immediate Cover/Dome Spawn at Charge Start + Failure Cost Tiering)**:
   - Ensure cover rocks (`P056`) and safe dome (`P014`) spawn and display **immediately when charging begins** (never after charge ends), and validate `P014` safe dome reachability from the farthest alive player at `20.8` studs/s (pull dome closer to centroid or extend charge duration if unreachable).
   - **B6F `P056` failure cost**: replace `LethalCurrentHp` instant-KO on first cover lesson with non-lethal heavy damage (`damageMode = "MaxHpRatio"`, `damageRatio = 0.28`, safe knockdown/getup).
   - **B12F `P014` failure cost**: retain personal `LethalCurrentHp` (never splashes to teammates) once reachability check passes.
9. **B9F Lion `P054` (Weapon-Fair Escape: `3.5s` Charge + Score-Based Wall Damage)**:
   - Extend `P054_CHARGE_DURATION_SEC` from `2.0` to `3.5` so slow Greatsword hunters can solo-escape reliably.
   - Add pure helper `BossGimmickRules.computePrisonWallHitScore(moveSlot)` (Normal=1, Charge1/Skill=2, Charge2/Charge3/Special=3–4) and set wall threshold `P054_WALL_SCORE_REQUIRED = 4` (or scale wall HP so 3 Greatsword hits break it) while preserving `damageStonePrison` API compatibility.
10. **B11F Inferno Bear `P028` & `P032` (Forced-Knockback Grace Window)**:
    - Add a pure `knockbackGraceUntil` check in `BossGimmickRules.stepChainTether` (`1.6s` grace after boss knockback or `P032` recall hit) so players pushed outside `16` studs by the boss are not immediately ticked before they can walk back in.
    - Lower `P032` recall `damageRatio` from `0.50` to `0.30` (late heavy).
11. **B12F Magma Dragon `P034` (Alive-Survivor Dynamic `6 * N` Score)**:
    - When a party member goes Downed/Leaves during `P034`, dynamically reduce `hitsRequired = math.max(6, 6 * aliveCount)` while preserving `hitsAccumulated`; never increase `hitsRequired` mid-cast if someone revives.
12. **B13F Polar Bear `P022` & `P031` (Chill Relief + Safe Boomerang Conversion)**:
    - Reduce `P022_CHILL_RATE_PER_SEC` from `10.0` to `6.5` (`~15.4s` from 0 to 100).
    - In `BossGimmickRules.stepCrossBoomerangs`:
      - Evaluate solo/body-collision eligibility using **elapsed time since launch** (`now - launchTime >= 0.8s`), NOT remaining lifetime.
      - If only 1 boomerang or 1 alive target remains in a party cast, automatically switch the remaining boomerang to **boss-body-collision mode** targeting the alive survivor.
      - Add `P031_MAX_DURATION_SEC = 28.0` safety cap (keep `P031_DURATION_SEC = 16.0` as default / tunable constant for pilot comparison) and clear boomerangs cleanly with no bonus reward on Stun/Knockdown/Wipe/Expiry, while granting weaken+chill pause on Pair/Boss collision or Tail Break.

### 3.2 38 New Boss SFX Keys in `SoundDataSheet.xlsx` (`Id 54..91`) + Once-Per-Cue Guard
- Add **22 shared combat/signature SFX rows (`Id 54..75`)** and **16 per-boss roar rows (`Id 76..91`: `BossRoar_100`..`BossRoar_115`)** to `src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx` exactly matching [BOSS_COMBAT_REDESIGN_V3.md §6.2](../BOSS_COMBAT_REDESIGN_V3.md#L211-L249).
- Use verified existing placeholder `AssetId`s from `SoundDataSheet.xlsx` (`9119144736`, `9120697984`, `9125403433`, `9118614058`, `9119902088`, `9126229490`, `9114863539`, `9117969584`, `9125641003`) with distinct `PlaybackSpeedMin`/`PlaybackSpeedMax` per key (especially pitch-differentiated `BossRoar_100` `1.65` down to `BossRoar_114` `0.52`, and `BossRoar_115` `1.75`) so real audio assets can later be hot-swapped purely in Excel.
- Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` to regenerate `SoundDataSheet.txt`.
- Wire `BossReflectActivate`, `BossReflectClang`, `BossReflectBreak`, `BossWeakenBreak`, `BossPillarCrash`, `BossBoomerangClash`, `BossPrisonTrap`, `BossPrisonShatter`, `BossChainLink`, `BossChainSnap`, `BossSpearHit`, `BossDomeOpen`, `BossExhaustedPant`, and `BossRoar_<MonsterId>` into existing event triggers in `DungeonRuntimeAdapter` / client SFX dispatch (guarding against duplicate playback per `castId + stageId + cueKey`).

## 4. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/BossRedesignPhase2.spec.luau` verifies all 12 signature fixes in §3.1 + verifies `SoundDataSheet.txt` contains all 38 new keys (`Id 54..91`) with valid `SpatialMode`, `AssetId`, and pitch ranges.
- [ ] All updated existing specs (`BossGimmickRules`, `BossMultiStageRules`, `BossPhase4B/4C/4D/5Sim`) pass with zero regressions.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` exits `0`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + Excel/Localization checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 5. Handoff Prompt (Copy & Paste into Cursor)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-247.md and docs/BOSS_COMBAT_REDESIGN_V3.md (§3.2 and §6.2) and implement strictly within TASK-247 Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (no N01-N10 changes, no BossTelegraphController 3D VFX overhaul, no Mixamo/Studio scripts). Do NOT hand-edit generated .txt tables; edit .xlsx via python openpyxl and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Boss -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-247.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
