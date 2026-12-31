# TASK-291: G04 Kettlebell Disaster HUD Callouts, EN+KO Localization, Trajectory/Bounce/Stumble VFX & SFX Wiring

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(EN+KO localization CSV sync, `SoundDataSheet.xlsx` SFX cues `105..109`, `BossGymComedyVfx` straight-flight & wall-bounce trajectory telegraphs / slip sparks / bounce debris / off-balance dizzy stars & overhead badges, `DungeonHudController` non-overlapping callouts, and Lune presentation contract tests)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (PASS 1364/1364 tests; filtered BossGymComedy 94/94)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Wire player-facing **G04: Kettlebell Disaster (`케틀벨 투척`)** presentation on the client — EN+KO callout localization, SFX cues (`105..109`), top-down straight-flight & wall-bounce landing telegraph visuals, accelerating swing badges & sweat puffs, slip-launch spark burst, wall-impact flash & landing debris, dizzy stars during `OffBalance`, and non-overlapping HUD callouts — driven strictly by the server packets implemented in `TASK-290`.

## 2. Scope & Files
### Create / Modify
- `src/localization/WildHunter.csv` *(append 6 EN+KO G04 keys, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` — NEVER hand-edit `WildHunter.rojo.csv` or `LocalizationKeys.luau`)*
- `src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx` *(append 5 G04 SFX rows `105..109`, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` — NEVER hand-edit `SoundDataSheet.txt`)*
- `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` *(extend `shouldPreemptCallout` so low-priority G04 banners `BossG04Spawn`, `BossG04Slip`, `BossG04OffBalance`, `BossG04Recovered` never overwrite `BossClimaxCombo` / `BossPartBreak` / `BossTimerExpired`, while `BossG04Topple` can preempt; add pure `resolveKettlebellVfxCounts(reducedVfx)` helper)*
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau` *(register `BossG04Spawn`, `BossG04Slip`, `BossG04OffBalance`, `BossG04Topple`, `BossG04Recovered` in `CALLOUT_STYLES`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossGymComedyVfx.luau` *(handle all 10 `G04Kettlebell*` packets inside `handlePacket`, step active G04 VFX inside `step`, group G04 runtime state into a single table to stay safely below Luau's 200-local register limit, and clean up ALL transient instances on `G04KettlebellEnd` / `clear()`)*
- `tests/unit/BossGymComedyPresentation.spec.luau` *(extend with Lune tests verifying all 6 EN+KO G04 CSV & `LocalizationKeys` entries, all 5 `SoundDataSheet.txt` cues `105..109`, G04 `shouldPreemptCallout` non-overlap rules, and `resolveKettlebellVfxCounts` budgets)*

### Out of Scope (Do NOT touch)
- `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `BossCombatFSM.luau` (`TASK-290` already DONE)
- `ConstDataSheet.xlsx`, `BossClipTimingConfig.luau`, `DungeonTableLoader.luau` (`TASK-289` already DONE)
- `BossTelegraphController.luau` *(already delegates `handlePacket`, `step`, and `clear` directly to `BossGymComedyVfx`!)*
- `BossCutsceneDriver.luau` or `BossCombatOverlay.luau` *(existing `syncBossGymProps` already tracks `GymHandSide = "BothKettlebell"` via `pivotKettlebellToHands`, and `BurstBanner` already shows `Groggy` automatically on `GroggyExpose`!)*
- Any lobby / Pen / CompanionGradeVisual / Environment files
- Roblox Studio prefabs (`TASK-288` already DONE), `Boss.model.json`, or `default.project.json`

## 3. Reference
- Server packet contract emitted by `TASK-290` (`src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`):
  - `G04KettlebellSpawn`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, kettlebellScale, totalSwings, counterThreshold }`
  - `G04KettlebellRun`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, targetX, targetZ, floorY }`
  - `G04KettlebellSwing`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, swingIndex, totalSwings, swingSpeedMult, kettlebellScale }`
  - `G04KettlebellAimLock`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, impactX, impactZ, bounceX, bounceZ, lineHalfWidth, bounceRadius, flightDurationSec, bounceDurationSec, floorY }`
  - `G04KettlebellLaunch`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, impactX, impactZ, bounceX, bounceZ, lineHalfWidth, bounceRadius, flightDurationSec, bounceDurationSec, floorY, kettlebellScale }`
  - `G04KettlebellWallBounce`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, targetX, targetZ, bounceRadius, bounceDurationSec, floorY }`
  - `G04KettlebellBounceLand`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, bounceRadius, floorY }`
  - `G04KettlebellOffBalance`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, offBalanceSec, counterThreshold }`
  - `G04KettlebellTopple`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, kettlebellScale }`
  - `G04KettlebellEnd`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, reason }`
- Responsive UI rules: `docs/UI_GUIDELINES.md` (use existing `BossCallout` slot in `DungeonHudController`; never place UI in mobile bottom-right `Y >= 0.66`; all 3D `BillboardGui`s MUST use stud-scaled `UDim2.fromScale` — NEVER `UDim2.fromOffset`).

## 4. Specification & Data Contracts

### A. Localization (`src/localization/WildHunter.csv`)
Append these 6 rows and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly`:

| Key | Source (EN) | ko (KO) |
|---|---|---|
| `Boss.Callout.G04.Spawn` | `Boss grabbed a heavy kettlebell! Watch the swing!` | `보스가 초대형 케틀벨을 잡았다! 스윙을 주시하라!` |
| `Boss.Callout.G04.Slip` | `Kettlebell slipped! Dodge the path and wall bounce!` | `케틀벨이 손에서 미끄러졌다! 궤도와 벽 바운스를 피해라!` |
| `Boss.Callout.G04.OffBalance` | `Boss lost its balance! Strike now to knock it down!` | `보스가 균형을 잃고 휘청인다! 지금 공격해 넘어뜨려라!` |
| `Boss.Callout.G04.Topple` | `Timber! Off-balance boss knocked flat — strike now!` | `균형 붕괴 성공! 보스가 완전히 쓰러졌다 — 지금 공격하라!` |
| `Boss.Callout.G04.Recovered` | `Boss caught its footing just in time!` | `보스가 간신히 균형을 되찾았다!` |
| `Boss.Gimmick.DisasterKettlebell` | `Disaster Kettlebell` | `대참사 케틀벨` |

### B. Audio Cues (`src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx`)
Append 5 rows (IDs `105..109` — live table currently ends at Id `104` `BossProteinRage`) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`:

| Id | Key | Category | SpatialMode | AssetId | Volume | PlaybackSpeedMin | PlaybackSpeedMax | Looped | Cooldown | MaxConcurrent | Priority | MinDist | MaxDist | FadeIn | FadeOut | MaxDuration | Enabled | Note |
|---:|---|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| `105` | `BossKettlebellDrop` | `Combat` | `World3D` | `rbxassetid://9114863539` | `0.86` | `0.72` | `0.82` | `0` | `0.2` | `2` | `86` | `18` | `160` | `0` | `0.12` | `1.6` | `1` | G04 heavy iron kettlebell arena drop thud |
| `106` | `BossKettlebellSwing` | `Combat` | `World3D` | `rbxassetid://9119144736` | `0.72` | `0.86` | `1.12` | `0` | `0.15` | `2` | `80` | `16` | `150` | `0` | `0.08` | `1.0` | `1` | G04 accelerating kettlebell whoosh swing |
| `107` | `BossKettlebellSlip` | `Combat` | `Global2D` | `rbxassetid://9119902088` | `0.90` | `1.28` | `1.38` | `0` | `0.15` | `2` | `90` | `0` | `0` | `0` | `0.12` | `1.6` | `1` | G04 kettlebell slip-launch comic zip and chime |
| `108` | `BossKettlebellBounce` | `Combat` | `World3D` | `rbxassetid://9114863539` | `0.92` | `0.88` | `1.02` | `0` | `0.12` | `3` | `88` | `18` | `170` | `0` | `0.12` | `1.8` | `1` | G04 kettlebell wall ricochet and landing slam |
| `109` | `BossKettlebellTopple` | `Combat` | `Global2D` | `rbxassetid://9114863539` | `0.96` | `1.06` | `1.16` | `0` | `0.15` | `2` | `92` | `0` | `0` | `0` | `0.15` | `2.2` | `1` | G04 off-balance boss counter topple crash |

### C. Pure Presentation Helpers (`BossGymComedyRules.luau`)
```luau
export type KettlebellVfxCounts = {
	slipSparks: number,
	bounceDebris: number,
	swingSweat: number,
}

-- Extend LOW_PRIORITY_COMEDY_CALLOUTS inside shouldPreemptCallout to include:
--   BossG04Spawn, BossG04Slip, BossG04OffBalance, BossG04Recovered
-- (BossG04Topple remains allowed to preempt high-priority callouts.)

-- Normal: { slipSparks = 8, bounceDebris = 10, swingSweat = 4 }
-- reducedVfx = true: { slipSparks = 4, bounceDebris = 5, swingSweat = 2 }
function BossGymComedyRules.resolveKettlebellVfxCounts(reducedVfx: boolean?): KettlebellVfxCounts
```

### D. HUD Callouts (`DungeonHudController.client.luau`)
Add 5 styles to `CALLOUT_STYLES`:
- `BossG04Spawn`: `Keys.Boss_Callout_G04_Spawn`, amber-orange `Color3.fromRGB(251, 146, 60)`, `durationSec = 2.6`
- `BossG04Slip`: `Keys.Boss_Callout_G04_Slip`, hazard-red-orange `Color3.fromRGB(249, 115, 22)`, `durationSec = 2.8`
- `BossG04OffBalance`: `Keys.Boss_Callout_G04_OffBalance`, bright-amber `Color3.fromRGB(250, 204, 21)`, `durationSec = 3.2`
- `BossG04Topple`: `Keys.Boss_Callout_G04_Topple`, `goldColor`, `durationSec = 2.6`
- `BossG04Recovered`: `Keys.Boss_Callout_G04_Recovered`, slate-sky `Color3.fromRGB(148, 163, 184)`, `durationSec = 2.0`

### E. Client VFX & SFX (`BossGymComedyVfx.luau`)
Keep all G04 transient state inside a single module-level state table (`g04State`) so `BossGymComedyVfx.luau` stays well under Luau's 200-local register limit. All spawned parts MUST have `Anchored = true, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false`, and all `BillboardGui`s MUST use stud-scaled `UDim2.fromScale`.
Handle all 10 `G04Kettlebell*` packets inside `BossGymComedyVfx.handlePacket(packet, deps)` and clean up ALL transient instances on `G04KettlebellEnd` / `clear()`:
1. `G04KettlebellSpawn`:
   - Play `"BossKettlebellDrop"` at `Vector3.new(originX, floorY + 2.0, originZ)`.
   - Trigger `deps.banner("BossG04Spawn")`.
   - Spawn an amber landing ring (`Color3.fromRGB(251, 146, 60)`) at `(originX, floorY + 0.35, originZ)` pulsing for `1.0s`.
2. `G04KettlebellRun`:
   - Spawn brief chase dust puffs behind the boss (`0.6s`).
3. `G04KettlebellSwing`:
   - Clear landing ring.
   - Play `"BossKettlebellSwing"` at `Vector3.new(originX, floorY + 4.5, originZ)`.
   - Show/update a compact stud-scaled overhead swing badge (`UDim2.fromScale(4.6, 1.8)`) above the boss displaying `"SWING " .. swingIndex .. "/" .. totalSwings` (shifting amber -> bright orange -> hazard red as `swingIndex` accelerates!).
   - On `swingIndex >= 2`, emit `counts.swingSweat` sweat/spark floaters around the boss (`0.75s`) to foreshadow the impending grip slip!
4. `G04KettlebellAimLock`:
   - Draw the **top-down straight-flight corridor telegraph** (`origin -> impact`, width `lineHalfWidth * 2`, height `0.16`, neon orange-red `Color3.fromRGB(249, 115, 22)` at `floorY + 0.22`) so players can sidestep immediately!
   - Draw a crisp **wall-impact diamond/ring marker** at `(impactX, floorY + 0.28, impactZ)`, a thinner **bounce connector beam** (`impact -> bounce`), and a **circular bounce-landing AoE telegraph disc** at `(bounceX, floorY + 0.20, bounceZ)` with diameter `bounceRadius * 2`!
5. `G04KettlebellLaunch`:
   - Clear the swing badge.
   - Play `"BossKettlebellSlip"` (Global2D).
   - Trigger `deps.banner("BossG04Slip")`.
   - Spawn `counts.slipSparks` bright gold/orange spark bursts at `(originX, floorY + 4.0, originZ)` (`0.65s`) and brighten the flight corridor telegraph during active flight.
6. `G04KettlebellWallBounce`:
   - Clear the straight-flight corridor telegraph (keeping the bounce-landing AoE telegraph pulsing brightly until impact!).
   - Play `"BossKettlebellBounce"` at `Vector3.new(originX, floorY + 3.0, originZ)`.
   - Spawn a wall-impact shock flash ring + `counts.slipSparks` wall sparks at `(originX, floorY + 1.5, originZ)` (`0.55s`).
7. `G04KettlebellBounceLand`:
   - Clear the bounce-landing AoE telegraph and bounce connector beam immediately.
   - Play `"BossKettlebellBounce"` at `Vector3.new(originX, floorY + 1.5, originZ)`.
   - Spawn an expanding slam shock ring (`radius = bounceRadius`, fading over `0.45s`) + `counts.bounceDebris` small iron/ice debris chunks arcing outward (`0.85s`) at `(originX, floorY + 0.35, originZ)`.
8. `G04KettlebellOffBalance`:
   - Trigger `deps.banner("BossG04OffBalance")`.
   - Attach/track a stud-scaled dizzy overhead indicator (`UDim2.fromScale(4.8, 2.0)`, e.g., `"💫 ???"` cycling gold stars) above `deps.findArenaBossRoot()` for up to `offBalanceSec` (cleared immediately on `G04KettlebellTopple` / `G04KettlebellEnd` / `clear()`).
9. `G04KettlebellTopple`:
   - Clear all G04 telegraphs, badges, and dizzy indicator immediately.
   - Play `"BossKettlebellTopple"` (Global2D).
   - Trigger `deps.banner("BossG04Topple")`.
   - Spawn a brief gold impact burst at `(originX, floorY + 1.2, originZ)` (`0.55s`).
10. `G04KettlebellEnd`:
    - Clear all G04 telegraphs, landing ring, swing badge, and dizzy indicator immediately.
    - If `packet.reason == "Recovered"`, trigger `deps.banner("BossG04Recovered")`.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/BossGymComedyPresentation.spec.luau` verifies all 6 G04 EN+KO localization entries (`WildHunter.csv` + `LocalizationKeys.luau`), all 5 G04 `SoundDataSheet.txt` cues (`105..109`), `shouldPreemptCallout` G04 non-overlap priority (`BossG04Spawn`/`BossG04Slip`/`BossG04OffBalance`/`BossG04Recovered` vs `BossG04Topple`), and `resolveKettlebellVfxCounts` budgets (normal + reducedVfx).
- [x] `scripts/sync-content.ps1 -LocalizationOnly` and `scripts/sync-content.ps1 -TablesOnly` ran cleanly (no stale generated files).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-290.md and docs/tasks/TASK-291.md, and implement strictly within TASK-291's Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (especially DungeonRuntimeDomain, DungeonRuntimeAdapter, BossCombatFSM, BossTelegraphController, BossCutsceneDriver, BossCombatOverlay, or any lobby/Pen files).
Never hand-edit generated files (WildHunter.rojo.csv, LocalizationKeys.luau, SoundDataSheet.txt): edit WildHunter.csv and SoundDataSheet.xlsx (IDs 105..109), then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` and `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Keep all G04 transient state inside a single module-level table in BossGymComedyVfx.luau to stay well below Luau's 200-local register limit.
Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossGymComedy -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-291.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
