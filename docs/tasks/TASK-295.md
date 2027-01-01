# TASK-295: G06 Treadmill Overdrive HUD Callouts, EN+KO Localization, Speed LED / Belt Slat / Wall-Crash VFX & SFX Wiring

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(EN+KO localization CSV sync, `SoundDataSheet.xlsx` SFX cues `110..114`, `BossGymComedyVfx` live `10 -> 20 -> 40 -> 80 -> 999` speed LED & `SpeedButton` color shift / `BeltSlat` speed pulse / launch sparks & wall-crash debris, `DungeonHudController` non-overlapping callouts, and Lune presentation contract tests)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (PASS 1380/1380 tests; filtered BossGymComedy 110/110)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Wire player-facing **G06: Treadmill Overdrive (`러닝머신 폭주`)** presentation on the client — EN+KO callout localization, SFX cues (`110..114`), stud-scaled overhead speed readout (`SPEED 10 → 20 → 40 → 80 → 999`), live `SpeedButton` color escalation & `BeltSlat` acceleration pulse on `G06OverdriveTreadmill`, rear friction sparks, `999` overdrive launch trail, wall-impact crash ring & debris, and non-overlapping HUD callouts — driven strictly by the server packets implemented in `TASK-294`.

## 2. Scope & Files
### Create / Modify
- `src/localization/WildHunter.csv` *(append 6 EN+KO G06 keys, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` — NEVER hand-edit `WildHunter.rojo.csv` or `LocalizationKeys.luau`)*
- `src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx` *(append 5 G06 SFX rows `110..114`, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` — NEVER hand-edit `SoundDataSheet.txt`)*
- `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` *(extend `shouldPreemptCallout` so low-priority G06 banners `BossG06Spawn`, `BossG06SpeedUp`, `BossG06Overdrive`, `BossG06Finished` never overwrite `BossClimaxCombo` / `BossPartBreak` / `BossTimerExpired`, while `BossG06WallCrash` can preempt; add pure `resolveTreadmillVfxCounts(reducedVfx)` helper)*
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau` *(register `BossG06Spawn`, `BossG06SpeedUp`, `BossG06Overdrive`, `BossG06WallCrash`, `BossG06Finished` in `CALLOUT_STYLES`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossGymComedyVfx.luau` *(handle all 8 `G06Treadmill*` packets inside `handlePacket`, step active G06 VFX inside `step`, group ALL G06 runtime state into a single module-level table `g06State` to stay safely below Luau's 200-local register limit, and clean up ALL transient instances on `G06TreadmillEnd` / `clear()`)*
- `tests/unit/BossGymComedyPresentation.spec.luau` *(extend with Lune tests verifying all 6 EN+KO G06 CSV & `LocalizationKeys` entries, all 5 `SoundDataSheet.txt` cues `110..114`, G06 `shouldPreemptCallout` non-overlap rules, and `resolveTreadmillVfxCounts` budgets)*

### Out of Scope (Do NOT touch)
- `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `BossCombatFSM.luau` (`TASK-294` already DONE)
- `ConstDataSheet.xlsx`, `BossClipTimingConfig.luau`, `DungeonTableLoader.luau` (`TASK-293` already DONE)
- `BossTelegraphController.luau` *(already delegates `handlePacket`, `step`, and `clear` directly to `BossGymComedyVfx`!)*
- `BossCutsceneDriver.luau` or `BossCombatOverlay.luau` *(existing `BurstBanner` already shows `Groggy` automatically on `GroggyExpose`!)*
- Any lobby / Pen / CompanionGradeVisual / Environment files
- Roblox Studio prefabs (`TASK-292` already DONE), `Boss.model.json`, or `default.project.json`

## 3. Reference
- Server packet contract emitted by `TASK-294` (`src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`):
  - `G06TreadmillSpawn`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, treadmillScale, speedTier, speedValue }`
  - `G06TreadmillRun`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, targetX, targetZ, floorY }`
  - `G06TreadmillMount`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, consoleX, consoleZ, floorY, treadmillScale, speedTier, speedValue }`
  - `G06TreadmillSpeedUp`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, treadmillX, treadmillZ, floorY, treadmillScale, speedTier, speedValue, reachedOverdrive999 }`
  - `G06TreadmillLaunch`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, targetX, targetZ, reboundX, reboundZ, floorY, treadmillScale, launchDurationSec, launchApexHeight }`
  - `G06TreadmillWallCrash`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, reboundX, reboundZ, floorY, treadmillScale }`
  - `G06TreadmillKnockdown`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, downDurationSec }`
  - `G06TreadmillEnd`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, reason }`
- Prefab visual roles (`TASK-292` Delivery Record): `G06OverdriveTreadmill` in arena has `TreadmillRole` attributes `"SpeedButton"` (single button part to tint across speed tiers), `"BeltSlat"` (`BeltSlatIndex = 1..8`, to flash/chase along the belt!), and `Hitbox` attachments `VFX_Console`, `VFX_BeltRear`, `UI_Overhead`.
- Responsive UI rules: `docs/UI_GUIDELINES.md` (use existing `BossCallout` slot in `DungeonHudController`; never place UI in mobile bottom-right `Y >= 0.66`; all 3D `BillboardGui`s MUST use stud-scaled `UDim2.fromScale` — NEVER `UDim2.fromOffset`).

## 4. Specification & Data Contracts

### A. Localization (`src/localization/WildHunter.csv`)
Append these 6 rows and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly`:

| Key | Source (EN) | ko (KO) |
|---|---|---|
| `Boss.Callout.G06.Spawn` | `Treadmill dropped! Hit the front Speed + button!` | `러닝머신 등장! 전면 속도 + 버튼을 공격하라!` |
| `Boss.Callout.G06.SpeedUp` | `Speed up! Keep hitting the Speed + button to 999!` | `속도 상승! 속도 + 버튼을 계속 쳐서 999까지 올려라!` |
| `Boss.Callout.G06.Overdrive` | `SPEED 999 OVERDRIVE! Boss is flying into the wall!` | `속도 999 폭주! 보스가 벽으로 날아간다!` |
| `Boss.Callout.G06.WallCrash` | `CRASH! Boss slammed into the wall — strike now!` | `벽 충돌 성공! 보스가 뻗었다 — 지금 공격하라!` |
| `Boss.Callout.G06.Finished` | `Boss finished its cardio warm-up!` | `보스가 유산소 운동을 무사히 마쳤다!` |
| `Boss.Gimmick.OverdriveTreadmill` | `Overdrive Treadmill` | `폭주 러닝머신` |

### B. Audio Cues (`src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx`)
Append 5 rows (IDs `110..114` — live table currently ends at Id `109` `BossKettlebellTopple`) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`:

| Id | Key | Category | SpatialMode | AssetId | Volume | PlaybackSpeedMin | PlaybackSpeedMax | Looped | Cooldown | MaxConcurrent | Priority | MinDist | MaxDist | FadeIn | FadeOut | MaxDuration | Enabled | Note |
|---:|---|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| `110` | `BossTreadmillDrop` | `Combat` | `World3D` | `rbxassetid://9114863539` | `0.86` | `0.76` | `0.86` | `0` | `0.2` | `2` | `86` | `18` | `160` | `0` | `0.12` | `1.6` | `1` | G06 heavy treadmill arena drop thud |
| `111` | `BossTreadmillButtonBeep` | `Combat` | `World3D` | `rbxassetid://9119902088` | `0.88` | `1.05` | `1.45` | `0` | `0.1` | `3` | `88` | `18` | `160` | `0` | `0.08` | `1.0` | `1` | G06 speed button hit escalating beep |
| `112` | `BossTreadmillOverdrive` | `Combat` | `Global2D` | `rbxassetid://9119902088` | `0.94` | `1.45` | `1.60` | `0` | `0.15` | `2` | `92` | `0` | `0` | `0` | `0.12` | `1.8` | `1` | G06 speed 999 overdrive alarm and surge |
| `113` | `BossTreadmillLaunch` | `Combat` | `Global2D` | `rbxassetid://9119144736` | `0.90` | `1.20` | `1.35` | `0` | `0.15` | `2` | `90` | `0` | `0` | `0` | `0.12` | `1.4` | `1` | G06 boss launched backward off belt whoosh |
| `114` | `BossTreadmillWallCrash` | `Combat` | `Global2D` | `rbxassetid://9114863539` | `0.98` | `0.86` | `0.96` | `0` | `0.15` | `2` | `94` | `0` | `0` | `0` | `0.15` | `2.2` | `1` | G06 boss wall slam impact crash |

### C. Pure Presentation Helpers (`BossGymComedyRules.luau`)
```luau
export type TreadmillVfxCounts = {
	buttonSparks: number,
	launchSparks: number,
	wallDebris: number,
}

-- Extend LOW_PRIORITY_COMEDY_CALLOUTS inside shouldPreemptCallout to include:
--   BossG06Spawn, BossG06SpeedUp, BossG06Overdrive, BossG06Finished
-- (BossG06WallCrash remains allowed to preempt high-priority callouts.)

-- Normal: { buttonSparks = 6, launchSparks = 10, wallDebris = 12 }
-- reducedVfx = true: { buttonSparks = 3, launchSparks = 5, wallDebris = 6 }
function BossGymComedyRules.resolveTreadmillVfxCounts(reducedVfx: boolean?): TreadmillVfxCounts
```

### D. HUD Callouts (`DungeonHudController.client.luau`)
Add 5 styles to `CALLOUT_STYLES`:
- `BossG06Spawn`: `Keys.Boss_Callout_G06_Spawn`, lime-emerald `Color3.fromRGB(74, 222, 128)`, `durationSec = 2.6`
- `BossG06SpeedUp`: `Keys.Boss_Callout_G06_SpeedUp`, bright-amber `Color3.fromRGB(250, 204, 21)`, `durationSec = 2.2`
- `BossG06Overdrive`: `Keys.Boss_Callout_G06_Overdrive`, overdrive-red-orange `Color3.fromRGB(249, 115, 22)`, `durationSec = 2.6`
- `BossG06WallCrash`: `Keys.Boss_Callout_G06_WallCrash`, `goldColor`, `durationSec = 2.6`
- `BossG06Finished`: `Keys.Boss_Callout_G06_Finished`, slate-sky `Color3.fromRGB(148, 163, 184)`, `durationSec = 2.0`

### E. Client VFX & SFX (`BossGymComedyVfx.luau`)
Keep ALL G06 transient state inside a single module-level table (`g06State`) so `BossGymComedyVfx.luau` stays well under Luau's 200-local register limit. All spawned parts MUST have `Anchored = true, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false`, and all `BillboardGui`s MUST use stud-scaled `UDim2.fromScale`.
Handle all 8 `G06Treadmill*` packets inside `BossGymComedyVfx.handlePacket(packet, deps)` and clean up ALL transient instances on `G06TreadmillEnd` / `clear()`:
1. `G06TreadmillSpawn`:
   - Play `"BossTreadmillDrop"` at `Vector3.new(originX, floorY + 2.0, originZ)`.
   - Trigger `deps.banner("BossG06Spawn")`.
   - Spawn a bright emerald landing ring (`Color3.fromRGB(74, 222, 128)`) at `(originX, floorY + 0.35, originZ)` pulsing for `1.0s`.
2. `G06TreadmillRun`:
   - Spawn brief chase dust puffs behind the boss (`0.6s`).
3. `G06TreadmillMount`:
   - Clear landing ring.
   - Show a crisp stud-scaled overhead speed readout badge (`UDim2.fromScale(6.2, 2.4)`) anchored above the treadmill console displaying `"SPEED 10"` (plus subtle `"HIT +"` prompt) and highlight the live `G06OverdriveTreadmill` model's `SpeedButton` (lime) and `BeltSlat` chasing pulse in `step()`!
4. `G06TreadmillSpeedUp`:
   - Update the overhead speed badge to `"SPEED " .. tostring(packet.speedValue)` (`20` yellow, `40` orange, `80` hot-orange, `999` flashing crimson `"SPEED 999!!"`).
   - Tint the live `SpeedButton` part on `G06OverdriveTreadmill` to match the tier color (`10` lime -> `20` yellow -> `40` orange -> `80` red-orange -> `999` neon crimson) and accelerate the `BeltSlat` chase wave speed in `step()`!
   - Spawn `counts.buttonSparks` sparks at `(originX, floorY + 5.0, originZ)` (`0.55s`).
   - If `packet.reachedOverdrive999 == true`: play `"BossTreadmillOverdrive"` (Global2D) and trigger `deps.banner("BossG06Overdrive")`; else play `"BossTreadmillButtonBeep"` at `(originX, floorY + 4.5, originZ)` and trigger `deps.banner("BossG06SpeedUp")` (on `speedTier == 2` or `4` so rapid taps don't spam banners unnecessarily).
5. `G06TreadmillLaunch`:
   - Clear speed badge & stop belt slat pulse.
   - Play `"BossTreadmillLaunch"` (Global2D).
   - Spawn `counts.launchSparks` blazing orange-gold rubber/spark bursts at `(originX, floorY + 3.0, originZ)` (`0.70s`) plus a brief neon streak trail pointing toward `(targetX, floorY + 5.0, targetZ)`.
6. `G06TreadmillWallCrash`:
   - Play `"BossTreadmillWallCrash"` (Global2D).
   - Trigger `deps.banner("BossG06WallCrash")`.
   - Spawn an expanding wall-impact shock ring + `counts.wallDebris` ice/stone debris chunks arcing outward from `(originX, floorY + 3.5, originZ)` (`0.85s`).
7. `G06TreadmillKnockdown`:
   - Spawn a brief gold knockdown burst at `(originX, floorY + 1.2, originZ)` (`0.55s`).
8. `G06TreadmillEnd`:
   - Clear all G06 transient visuals (landing ring, speed badge, belt pulse state) immediately.
   - If `packet.reason == "Finished"`, trigger `deps.banner("BossG06Finished")`.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/BossGymComedyPresentation.spec.luau` verifies all 6 G06 EN+KO localization entries (`WildHunter.csv` + `LocalizationKeys.luau`), all 5 G06 `SoundDataSheet.txt` cues (`110..114`), `shouldPreemptCallout` G06 non-overlap priority (`BossG06Spawn`/`BossG06SpeedUp`/`BossG06Overdrive`/`BossG06Finished` vs `BossG06WallCrash`), and `resolveTreadmillVfxCounts` budgets (normal + reducedVfx).
- [ ] `scripts/sync-content.ps1 -LocalizationOnly` and `scripts/sync-content.ps1 -TablesOnly` ran cleanly (no stale generated files).
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-294.md and docs/tasks/TASK-295.md, and implement strictly within TASK-295's Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (especially DungeonRuntimeDomain, DungeonRuntimeAdapter, BossCombatFSM, BossTelegraphController, BossCutsceneDriver, BossCombatOverlay, or any lobby/Pen files).
Never hand-edit generated files (WildHunter.rojo.csv, LocalizationKeys.luau, SoundDataSheet.txt): edit WildHunter.csv and SoundDataSheet.xlsx (IDs 110..114), then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` and `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Keep all G06 transient state inside a single module-level table (`g06State`) in BossGymComedyVfx.luau to stay well below Luau's 200-local register limit.
Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossGymComedy -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-295.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
