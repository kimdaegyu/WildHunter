# TASK-246: Boss Combat Redesign v3.2 Phase 1 — Neutral N01–N10, 16-Boss AI Habits, Pilot Overrides & Passive DR Removal

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity (`Gemini Neon`) — *complex cross-system combat authority refactor spanning pure FSM/habit rules, multi-stage cast planner, runtime domain/adapter, and Excel data sheets*
- **Fallback Escalation**: N/A (executed directly by Antigravity)
- **Status**: DONE (1164/1164 tests, `scripts/verify.ps1` exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Implement Phase 1 of [BOSS_COMBAT_REDESIGN_V3.md](../BOSS_COMBAT_REDESIGN_V3.md): replace the uniform `BasicAttack` (`damageOnly/noInterrupt`) + `P065` + `P066_LeapSlam` neutral loop with 10 distinct Monster Hunter-style neutral moves (`N01`–`N10`), per-boss AI habit selection (`BossNeutralHabitRules`), separated walk vs approach chase speed, tail-break behavior changes across all 16 bosses, pilot supplementary signatures (`B1F P010`, `B10F P002_Magma`, `B15F P044_Hyper`, Tutorial neutral-only), and removal of `B7F`/`B13F` passive damage reduction.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossNeutralHabitRules.luau` *(new pure Luau)*
- `src/ReplicatedStorage/Shared/Rules/BossCombatFSM.luau` *(invariant windup/recovery floor under attack-speed/enrage, 2-segment move support for `N08`, weight modifier callback)*
- `src/ReplicatedStorage/Shared/Rules/BossMultiStageRules.luau` *(add `N01`–`N10`, `P002_Magma`, `P044_Hyper` builders with `damageOnly = false`, `noInterrupt = false`, tail-broken variants, locked endpoints)*
- `src/ReplicatedStorage/Shared/Rules/BossSignatureBudgetRules.luau` *(v3.2 schedule: Tutorial neutral-only, B1F `P010`, B10F `P002_Magma`, B15F `P044_Hyper` + `P035`, B2F final `P002` at 35%, retired 11 codes removed from active schedule, post-exchange collapse)*
- `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau` *(clip routing fallbacks for `N01`–`N10`, `P002_Magma`, `P044_Hyper`)*
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` *(integrate `BossNeutralHabitRules` habit weighting, `N05` rear-counter cooldown, `N01`→`N08` tiger preference without cutting `1.40s` recovery, per-boss approach speed)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(remove `B7F`/`B13F` passive DR, per-boss `Approach` speed + wolf flank/tiger crouch approach, `N08` 2-segment backstep+pounce wall-clamped endpoint, `N07` leap target landing, `P002_Magma` locked endpoint + small magma pools, `P044_Hyper` 3-dash clones)*
- `src/ReplicatedStorage/Shared/Table/BossPatternDataSheet.xlsx` + `MonsterDataSheet.xlsx` *(update 16 bosses to `N01`–`N10` + v3.2 signatures + per-boss `MoveSpeed`/`AttackSpeedMult`; sync via `scripts/sync-content.ps1 -TablesOnly`)*
- `tests/unit/BossNeutralHabitRules.spec.luau` *(new)*
- `tests/sim/BossNeutralPilotSim.spec.luau` *(new — Bull vs Magma Rhino, Fox vs Pomeranian habit differentiation, tail-break changes, `N01`–`N10` invariant timing floors, `P002_Magma` locked endpoint, `P044_Hyper`)*
- Update existing assertions in `tests/unit/BossSignatureBudgetRules.spec.luau`, `tests/sim/BossClashSim.spec.luau`, `tests/sim/BossTimelines.spec.luau` where they assert legacy B1F–B15F sheet rows.

### Out of Scope (Do NOT touch)
- Phase 2 (`TASK-247`): `P046` single-sequence reflect refactor, `P058`/`P031` weaken constant split, `P025` instant-donut removal, `P035` beam escape window, `P047` wave 2–3 telegraph boost, `P042`/`P056`/`P014`/`P054`/`P034`/`P028` fixes, and `SoundDataSheet.xlsx` 38 new SFX keys. *(Handed off to Cursor `Grok 4.7 High` next.)*
- Phase 3 (`TASK-248`): `BossTelegraphController` red ground telegraph removal, 3D Diegetic VFX, 16-boss attribute palettes, 2D frost vignette/HUD overlays. *(Handed off to Codex `GPT-6.3 Astra`.)*
- Phase 4 (`TASK-249`): `scripts/studio/bake_inplace_kfs.luau` and Studio `HasARD = true` Mixamo clip publishing.

## 3. Specification & Data Contracts
1. **Invariant Timing Floors (under AttackSpeed & Enrage)**:
   - Light jab windup `>= 0.45s`, heavy/swipe/wall-retargeted pounce windup `>= 0.65s`, jump wave windup `>= 0.90s`, mandatory dodge re-input gap `>= 1.30s`, minimum punish recovery `>= 1.40s`.
   - `BossCombatFSM.step` preserves promised recovery & minimum windup floors when `enrageSpeedMult > 1` or `AttackSpeedMult > 1`.
2. **10 Neutral Patterns (`N01`–`N10`)**:
   - All 10 set `damageOnly = false`, `noInterrupt = false` (no face-tank immunity). Light opener hits apply brief flinch (`knockbackDist = 0`, `downDurationSec = 0`); heavy finishers apply `Knockback`/`Knockdown`/`Launch`.
   - `N01` (`0..16`, recovery `1.40s`, 2-hit same axis), `N02` (`0..18`, 1st `0.50s` + 3rd heavy telegraph `>= 0.65s`, recovery `2.00s`, tail-broken `+0.40s`), `N03` (`0..18`, `1.05s` delayed slam, recovery `2.10s`, tail-broken `+0.60s`), `N04` (`0..17`, `0.65s`, 160° 2-hit, 1st light / 2nd knockback, recovery `1.60s`), `N05` (`0..20`, `0.75s`, `270°` tail sweep, recovery `1.70s`; tail-broken converts to short `10`-stud hip shove with `0.65x` damage — zero phantom tail reach), `N06` (`14..42`, `0.90s`, `32`-stud lunge, recovery `1.80s`; tail-broken triggers `2.20s` total stumble), `N07` (`18..38`, `0.85s` leap slam, recovery `1.90s`, tail-broken `+0.40s`), `N08` (`0..18`, 2-segment move: `-16` backstep in `0.55s` then `+24` pounce with `>= 0.65s` windup from clamped post-backstep origin, recovery `1.85s`; tail-broken `-30%` pounce dist / `-15%` speed), `N09` (`0..36`, `0.90s` jump-only wave, recovery `1.75s`; tail-broken `-15%` speed & `+0.40s`), `N10` (`10..44`, `0.95s` early-locked front breath/throw, recovery `2.00s`; tail-broken `-25%` range).
3. **Per-Boss AI Habit Rules (`BossNeutralHabitRules`)**:
   - Export `getProfile(monsterId)`, `computeWeightMultiplier(profile, patternCode, ctx)`, `getApproachConfig(monsterId)`, and `isNeutralCode(code)`.
   - Differentiate shared-kit pairs:
     - **B7F Bull (`107`) vs B10F Magma Rhino (`110`)**: Bull strongly prefers `N03` at close front (`<= 14`) and `N10` at far (`>= 24`); Rhino strongly prefers `N06` at mid-range (`14..38`) and `N09` at close (`<= 12`).
     - **B2F Fox (`102`) vs B15F Pomeranian (`115`)**: Fox prefers `N08` backstep-return at close/mid (`<= 18`) and `N06` after `N08`; Pomeranian alternates `N08` (return) vs `N06` (through-charge) inside the `14..18` overlap zone and favors `N01` quad-punch at close (`<= 12`).
     - **B8F Tiger (`108`)**: After `N01` finishes its full `1.40s` recovery, boosts `N08` on the next exchange.
     - **B1F–B15F `N05` guard**: Never fires `N05` back-to-back (opens at least one rear punish window after a sweep).
     - **Approach Speed Separation**: Per-boss approach speeds `24` (Tutorial) and `26..34` (B1F–B15F) with Wolf (`103`) lateral flank offset and Tiger (`108`) crouch-approach tag.
4. **Supplementary Signatures & Passive DR Removal**:
   - Tutorial (`100`): `0` signature slots (`N01`, `N02`, `N03` only).
   - B1F Rabbit (`101`): `P010` at `60%` HP (single wave intro).
   - B10F Magma Rhino (`110`): `P002_Magma` at `70%` and `35%` HP — locks wall-clamped charge endpoint & last magma drop at Lock time (never re-computed at fire), spawns small-radius (`9` studs, `12s` TTL) magma pools stopping before endpoint, tail-broken `2.2s` stumble.
   - B15F Pomeranian (`115`): `P044_Hyper` at `70%` HP (3 rapid dashes with clone count reduced on tail break + `2.5s` exhausted recovery) + `P035` at `30%` HP.
   - Remove passive `90%` (`B7F`) and `50%` (`B13F`) damage reduction in `DungeonRuntimeAdapter.stepPlan`.

## 4. Acceptance Criteria (Automated Tests Only)
- [ ] `BossNeutralHabitRules.spec.luau` verifies all 16 boss profiles, `N05` anti-repeat guard, Bull vs Rhino & Fox vs Pomeranian weight divergence, and approach speeds `>= 26` for B1F–B15F (`24` Tutorial).
- [ ] `BossNeutralPilotSim.spec.luau` verifies all 10 `N01`–`N10` plans (`damageOnly == false`, `noInterrupt == false`, invariant windup/recovery floors under `1.25x` & enrage, tail-broken changes including `N05` zero phantom reach and `N06` `2.2s` stumble, `N08` 2-segment clamped backstep+pounce), `P002_Magma` locked endpoint + small magma pools, and `P044_Hyper` 3-dash + `2.5s` exhausted recovery.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` succeeds cleanly.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + Excel/Localization checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 5. Handoff Prompt (Copy & Paste)
> Select model: **`Antigravity (Gemini Neon)`** *(executed directly as Phase 1 orchestrator+implementer)*
```text
Read docs/tasks/TASK-246.md and docs/BOSS_COMBAT_REDESIGN_V3.md and implement strictly within TASK-246 Scope & Files.
Do NOT modify anything listed under Out of Scope (Phase 2/3/4 items belong to TASK-247/248/249).
Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` after editing Excel sheets, then verify with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
On exit 0, update Status in docs/tasks/TASK-246.md to DONE with pass totals.
```
