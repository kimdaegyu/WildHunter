# TASK-207: B2F Fox Vertical Slice Pacing, Neutral Exchange Variety & Tail-Break Signature Payoff

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (1087/1087 tests passing)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Tune the B2F Crimson Striker Fox vertical slice and neutral combat cadence so players get fair dodge margins, a real `2.8–3.2s` Greatsword Charge3 punish window after signature patterns, varied directional neutral swings between signatures, an entrance-archway safe-entry delay before the opening charge, and a tangible Tail-break stumble bonus on the final `30%` charge.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/BossMultiStageRules.luau` *(tune `buildP015`, `buildP002`, and `buildP065` directional/flank variety)*
- `src/ReplicatedStorage/Shared/Table/BossPatternDataSheet.xlsx` + synced `src/ReplicatedStorage/Shared/Table/BossPatternDataSheet.txt` *(sync `P065` range `0..18` to close the `16..18` dead zone and sync `P015` recovery timing with `buildP015`; run `scripts/sync-content.ps1 -TablesOnly`)*
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau` *(track neutral `P065` variant rotation so same-direction cones never fire >2 times in a row, pass `neutralSwingIndex` / `tailBroken` context, and gate opening signature until the engaging player clears the entrance archway threshold + `0.50s` settle buffer)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(pass `brokenParts` and `neutralSwingVariant` into `BossMultiStageRules.buildCastPlan`)*
- `tests/unit/BossMultiStageRules.spec.luau` & `tests/sim/BossTimelines.spec.luau` & `tests/sim/BossClashSim.spec.luau` *(verify `P015` 2-burst gap & walk-escape after burst-1 knockback, `P002` tail-broken stumble recovery, `P065` directional alternation, `16..18` range coverage, and entrance-archway delay)*

### Out of Scope (Do NOT touch)
- Do NOT modify `BossSignatureBudgetRules.luau` schedules (`TASK-206`, prerequisite).
- Do NOT touch `CombatCcRules.luau` DoT logic (`TASK-205`).
- Do NOT touch `BossPoseRules.luau` grounding or animation assets (`TASK-208` / `TASK-209`).
- Do NOT hand-edit `BossPatternDataSheet.txt` without editing `BossPatternDataSheet.xlsx` and running `scripts/sync-content.ps1 -TablesOnly`.

## 3. Reference
- `docs/COMBAT_IMPROVEMENT_REVIEW.md` (§2 영상 분석, §3 여우 한 판의 예시 & 핵심기 사이의 교전, Antigravity 검토표)
- `src/ReplicatedStorage/Shared/Table/WeaponMoveDataSheet.xlsx` (Greatsword `Charge3` minimum first-hit time = `2.41s`)

## 4. Specification & Data Contracts
1. **`P015` Anti-Chain-Hit & Punish Window (`buildP015` in `BossMultiStageRules.luau`)**:
   - Default burst count: **`2`** (overrideable via `ctx.burstCount` clamped `1..3`, replacing legacy 5-burst spam).
   - Burst interval: widen from `0.90s` to **`1.15s`** while keeping `lockAt = stageStart + 0.20s`, `hitStart = lockAt + 1.10s`, `hitEnd = hitStart + 0.20s` (total last hit end for 2 bursts = `1.15 + 0.20 + 1.10 + 0.20 = 2.65s`).
   - Rationale: If hit by burst 1 (`Knockback = 0.45s` + `0.30s` reaction buffer), remaining walk time before burst 2 is `1.15 - 0.45 - 0.30 = 0.40s` (`6.4` studs + roll availability), preventing deterministic burst-1 -> burst-2 chain-hits.
   - Post-last-burst recovery: `recoveryEndServerTime = last.stage.hitEndServerTime + 2.95 * ts` (base speed `2.95s` effective punish window, allowing Greatsword `Charge3` `2.41s` + approach). Sync `BossPatternDataSheet.xlsx` `P015` `HitEndSec = 2.65`, `RecoveryEndSec = 5.60` so FSM, CastPlan, and clip end on the same clock.
2. **`P002` Tail-Break Stumble Payoff (`buildP002` in `BossMultiStageRules.luau`)**:
   - Standard recovery: `hitEnd + 2.85 * ts` (enough for side-step + counter).
   - When `ctx.brokenParts ~= nil and ctx.brokenParts.Tail == true`: boss loses balance while braking and stumbles an extra step -> **`recoveryEndServerTime = hitEnd + 3.75 * ts`** (`+0.90s` extra punish window) and set `plan.resolvedVariant = "P002_TailBrokenStumble"` so adapters/clips can trigger the stumble visual.
3. **Neutral Exchange Variety (`buildP065` + `DungeonRuntimeDomain.luau`)**:
   - Extend `CastPlanContext` with optional `p065Variant: ("LeftSwipe" | "RightSwipe" | "FlankCheck")?`.
   - `LeftSwipe` / `RightSwipe`: offset cone center by `-18°` / `+18°` (`halfAngleDeg = 50`, `radius = 15.5`), alternating direction and enforcing **max 2 consecutive same-direction cones**.
   - `FlankCheck`: rear/side sweep (`halfAngleDeg = 65`, `radius = 14`, directed behind/side of boss) when players camp behind the boss; if `ctx.brokenParts.Tail == true`, `FlankCheck` is either skipped back to a front swipe or has reduced `radius = 10` and `+0.50s` recovery exposure so Tail-break stays rewarding.
   - In `BossPatternDataSheet.xlsx`, widen `P065` `MaxRange` from `16` to **`18`** across all 16 bosses (closing the `16..18` stud dead zone between `P065 (0..16)` and `P066_LeapSlam (18..34)`). Ensure `Approach` smoothly chases targets at `> 34` studs or while `P066_LeapSlam` is on cooldown without stalling.
4. **Entrance Archway Safe-Entry Delay (`DungeonRuntimeDomain.luau`)**:
   - In `playmovie1.mp4` (`00:40`), the entrance archway occludes the center camera as `P002` begins.
   - When `bossEncounterActive` first flips `true`, require either (a) the engaging player to be at least `12` studs inside the arena rim (`distFromCenter <= arenaRadius - 12`), OR (b) `0.50s` elapsed since encounter start (`bossEntryReadyAt = now + 0.50`), before firing the opening `triggerOnStart` signature slot. Never freeze the player; only delay the boss's first signature telegraph so the player has clean sightlines.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/BossMultiStageRules.spec.luau` verifies `P015` 2-burst `1.15s` spacing, `2.95s` recovery window, `P002` normal vs `Tail`-broken `+0.90s` stumble variant, and `P065` Left/Right/FlankCheck alternation & Tail-broken weakening.
- [x] `tests/sim/BossTimelines.spec.luau` and `tests/sim/BossClashSim.spec.luau` verify zero `16..18` stud dead zone, Greatsword `Charge3` (`2.41s`) fits inside `P015` / `P002` recovery, and entrance safe-entry delay prevents frame-0 archway-blocked opening telegraphs.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` succeeds cleanly.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content check + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-207.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. After updating BossPatternDataSheet.xlsx, run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossMultiStage -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-207.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
