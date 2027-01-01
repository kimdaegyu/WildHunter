# TASK-300: G05 Push-Up Madness HUD Callouts, EN+KO Localization, Alternating Cross Shockwave & Back-Plate VFX/SFX Wiring

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(EN+KO localization CSV sync, `SoundDataSheet.xlsx` SFX cues `115..119`, `BossGymComedyRules` callout preemption & VFX budget helpers, `BossGymComedyVfx` alternating `+`/`×` 4-lane telegraph strips & shockwave pulses + palm pad flashes + 1/2/3 back-plate clang/burst VFX + overhead rep/plate counter, `DungeonHudController` non-overlapping callouts, and Lune presentation contract tests)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (PASS 1402/1402 tests across 131 files; filtered BossGymComedy 131/131, exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Wire player-facing **G05: Push-Up Madness (`팔굽혀펴기 충격파`)** presentation on the client — EN+KO callout localization, SFX cues (`115..119`), stud-scaled overhead rep & back-plate counter (`REP 1/5 • PLATES 0/3`), live alternating 4-lane `+` / `×` ground telegraph strips that clearly expose the 45° safe lanes, palm-slam shockwave energy bursts, 1→2→3 back-plate clang sparks & 3-plate overload crush scatter burst, chest-pump finisher pulse ring, and non-overlapping HUD callouts — driven strictly by the server packets implemented in `TASK-299`.

## 2. Scope & Files
### Create / Modify
- `src/localization/WildHunter.csv` *(append 6 EN+KO G05 keys AND update `Cheat.TriggerGymComedy.Desc` / `Cheat.TriggerGymComedy.P1` to include `G05`, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` — NEVER hand-edit `WildHunter.rojo.csv` or `LocalizationKeys.luau`)*
- `src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx` *(append 5 G05 SFX rows `115..119`, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` — NEVER hand-edit `SoundDataSheet.txt`)*
- `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` *(extend `LOW_PRIORITY_COMEDY_CALLOUTS` inside `shouldPreemptCallout` to include `BossG05Spawn`, `BossG05BackPlate`, `BossG05Finisher`, `BossG05Completed` while keeping `BossG05Crush` able to preempt; add pure `resolvePushUpVfxCounts(reducedVfx)` helper)*
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau` *(register `BossG05Spawn`, `BossG05BackPlate`, `BossG05Crush`, `BossG05Finisher`, `BossG05Completed` in `CALLOUT_STYLES`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossGymComedyVfx.luau` *(handle all 8 `G05PushUp*` packets inside `handlePacket`, step active G05 VFX inside `step`, group ALL G05 runtime state into a single module-level table `g05State` to stay safely below Luau's 200-local register limit, and clean up ALL transient instances on `G05PushUpEnd` / `clear()`)*
- `tests/unit/BossGymComedyPresentation.spec.luau` *(extend with Lune tests verifying all 6 EN+KO G05 CSV & `LocalizationKeys` entries, all 5 `SoundDataSheet.txt` cues `115..119`, G05 `shouldPreemptCallout` non-overlap rules, and `resolvePushUpVfxCounts` budgets)*

### Out of Scope (Do NOT touch)
- `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `BossCombatFSM.luau`, `CheatRules.luau` (`TASK-299` already DONE)
- `ConstDataSheet.xlsx`, `BossClipTimingConfig.luau`, `DungeonTableLoader.luau` (`TASK-298` already DONE)
- `BossTelegraphController.luau`, `BossCutsceneDriver.luau`, `BossCombatOverlay.luau`
- Any lobby / Pen / CompanionGradeVisual / Environment files
- Roblox Studio prefabs (`TASK-297` already DONE), `Boss.model.json`, or `default.project.json`

## 3. Reference
- Server packet contract emitted by `TASK-299` (`src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`):
  - `G05PushUpSpawn`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, faceX, faceZ, floorY, matScale, totalReps }`
  - `G05PushUpRun`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, targetX, targetZ, floorY }`
  - `G05PushUpRep`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, faceX, faceZ, floorY, matScale, repIndex, totalReps, wavePattern, repDurationSec, laneHalfWidth, laneLength, backPlates }`
  - `G05PushUpShockwave`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, faceX, faceZ, floorY, matScale, repIndex, totalReps, wavePattern, laneHalfWidth, laneLength }`
  - `G05PushUpBackPlate`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, matScale, backPlates, crushed }`
  - `G05PushUpCrush`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, matScale, downDurationSec }`
  - `G05PushUpFinisher`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, matScale, isPulse }`
  - `G05PushUpEnd`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, reason }`
- Prefab visual roles (`TASK-297` Delivery Record): `G05PushUpMat` in arena has `MatRole` attributes `"PalmPadL"` / `"PalmPadR"` (pulse/brighten on shockwaves!), and `MatRoot` attachments `VFX_PalmL`, `VFX_PalmR`, `VFX_BackLoad`, `UI_Overhead`.
- Responsive UI rules: `docs/UI_GUIDELINES.md` (use existing `BossCallout` slot in `DungeonHudController`; never place UI in mobile bottom-right `Y >= 0.66`; all 3D `BillboardGui`s MUST use stud-scaled `UDim2.fromScale` — NEVER `UDim2.fromOffset`).

## 4. Specification & Data Contracts

### A. Localization (`src/localization/WildHunter.csv`)
Append these 6 rows (and update `Cheat.TriggerGymComedy.Desc` & `Cheat.TriggerGymComedy.P1` to list `G02/G03/G01/G04/G06/G05`), then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly`:

| Key | Source (EN) | ko (KO) |
|---|---|---|
| `Boss.Callout.G05.Spawn` | `Push-up mat! Dodge the +/× lanes & attack to stack plates!` | `팔굽혀펴기 매트! +/× 충격파 사이로 파고들어 원판을 쌓아라!` |
| `Boss.Callout.G05.BackPlate` | `Weight plate stacked on the boss's back! Keep attacking!` | `보스 등에 원판 적재! 계속 공격해 짓눌러라!` |
| `Boss.Callout.G05.Crush` | `OVERLOAD CRUSH! Boss flattened under 3 plates — strike now!` | `과부하 붕괴! 보스가 원판에 깔렸다 — 지금 공격하라!` |
| `Boss.Callout.G05.Finisher` | `Boss finished all 5 push-ups! Watch out for the chest-pump wave!` | `팔굽혀펴기 5회 완주! 가슴 펌핑 충격파를 조심하라!` |
| `Boss.Callout.G05.Completed` | `Boss is catching its breath after push-ups!` | `보스가 팔굽혀펴기를 마치고 숨을 고른다!` |
| `Boss.Gimmick.PushUpMat` | `Push-Up Mat` | `팔굽혀펴기 매트` |

### B. Audio Cues (`src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx`)
Append 5 rows (IDs `115..119` — live table currently ends at Id `114` `BossTreadmillWallCrash`) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`:

| Id | Key | Category | SpatialMode | AssetId | Volume | PlaybackSpeedMin | PlaybackSpeedMax | Looped | Cooldown | MaxConcurrent | Priority | MinDist | MaxDist | FadeIn | FadeOut | MaxDuration | Enabled | Note |
|---:|---|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| `115` | `BossPushUpMatDrop` | `Combat` | `World3D` | `rbxassetid://9114863539` | `0.82` | `0.82` | `0.92` | `0` | `0.2` | `2` | `84` | `18` | `160` | `0` | `0.12` | `1.4` | `1` | G05 rubber gym mat arena drop thud |
| `116` | `BossPushUpShockwave` | `Combat` | `World3D` | `rbxassetid://9114863539` | `0.90` | `0.95` | `1.15` | `0` | `0.12` | `3` | `88` | `20` | `180` | `0` | `0.10` | `1.5` | `1` | G05 alternating plus/cross palm shockwave blast |
| `117` | `BossPushUpPlateClang` | `Combat` | `Global2D` | `rbxassetid://9119902088` | `0.88` | `1.00` | `1.28` | `0` | `0.12` | `3` | `90` | `0` | `0` | `0` | `0.08` | `1.2` | `1` | G05 heavy weight plate stacked onto boss back clang |
| `118` | `BossPushUpCrush` | `Combat` | `Global2D` | `rbxassetid://9114863539` | `0.98` | `0.78` | `0.88` | `0` | `0.15` | `2` | `94` | `0` | `0` | `0` | `0.15` | `2.2` | `1` | G05 3-plate overload crush flatten impact |
| `119` | `BossPushUpFinisherPulse` | `Combat` | `Global2D` | `rbxassetid://9119144736` | `0.92` | `0.88` | `0.98` | `0` | `0.15` | `2` | `90` | `0` | `0` | `0` | `0.12` | `1.8` | `1` | G05 5-rep completion chest-pump finisher pulse |

### C. Pure Presentation Helpers (`BossGymComedyRules.luau`)
```luau
export type PushUpVfxCounts = {
	laneSparks: number,
	plateSparks: number,
	crushDebris: number,
}

-- Extend LOW_PRIORITY_COMEDY_CALLOUTS inside shouldPreemptCallout to include:
--   BossG05Spawn, BossG05BackPlate, BossG05Finisher, BossG05Completed
-- (BossG05Crush remains allowed to preempt high-priority callouts.)

-- Normal: { laneSparks = 8, plateSparks = 6, crushDebris = 12 }
-- reducedVfx = true: { laneSparks = 4, plateSparks = 3, crushDebris = 6 }
function BossGymComedyRules.resolvePushUpVfxCounts(reducedVfx: boolean?): PushUpVfxCounts
```

### D. HUD Callouts (`DungeonHudController.client.luau`)
Add 5 styles to `CALLOUT_STYLES`:
- `BossG05Spawn`: `Keys.Boss_Callout_G05_Spawn`, emerald-cyan `Color3.fromRGB(45, 212, 191)`, `durationSec = 2.6`
- `BossG05BackPlate`: `Keys.Boss_Callout_G05_BackPlate`, bright-amber `Color3.fromRGB(250, 204, 21)`, `durationSec = 2.0`
- `BossG05Crush`: `Keys.Boss_Callout_G05_Crush`, `goldColor`, `durationSec = 2.6`
- `BossG05Finisher`: `Keys.Boss_Callout_G05_Finisher`, orange-red `Color3.fromRGB(249, 115, 22)`, `durationSec = 2.4`
- `BossG05Completed`: `Keys.Boss_Callout_G05_Completed`, slate-sky `Color3.fromRGB(148, 163, 184)`, `durationSec = 2.0`

### E. Client VFX & SFX (`BossGymComedyVfx.luau`)
Keep ALL G05 transient state inside a single module-level table (`g05State`) so `BossGymComedyVfx.luau` stays well under Luau's 200-local register limit. All spawned parts MUST have `Anchored = true, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false`, and all `BillboardGui`s MUST use stud-scaled `UDim2.fromScale`.
Handle all 8 `G05PushUp*` packets inside `BossGymComedyVfx.handlePacket(packet, deps)` and clean up ALL transient instances on `G05PushUpEnd` / `clear()`:
1. `G05PushUpSpawn`:
   - Play `"BossPushUpMatDrop"` at `(originX, floorY + 1.5, originZ)`.
   - Trigger `deps.banner("BossG05Spawn")`.
   - Spawn an emerald-gold landing ring (`Color3.fromRGB(45, 212, 191)`) at `(originX, floorY + 0.35, originZ)` pulsing for `0.9s`.
2. `G05PushUpRun`:
   - Spawn brief chase dust puffs behind the boss (`0.6s`).
3. `G05PushUpRep`:
   - Clear landing ring and any previous rep's 4-lane telegraph strips.
   - Show/update a stud-scaled overhead badge (`UDim2.fromScale(7.2, 2.4)`) above the mat displaying `"REP " .. repIndex .. "/" .. totalReps .. "  •  PLATES " .. backPlates .. "/3"` (plus `"+"` or `"×"` wave icon).
   - Spawn **2 intersecting ground telegraph strips** (forming the 4-lane `+` when `wavePattern == "Plus"`, or rotated `45°` for `×` when `wavePattern == "Cross"`, length `2 * laneLength`, width `2 * laneHalfWidth`, height `0.18` at `floorY + 0.16`, aligned with `(faceX, faceZ)`), smoothly filling/brightening over `repDurationSec` in `step()` so players immediately see the 45° safe lanes!
4. `G05PushUpShockwave`:
   - Play `"BossPushUpShockwave"` at `(originX, floorY + 1.5, originZ)`.
   - Clear the telegraph strips and burst 2 bright cyan/amber neon shockwave beams along the exact `+` or `×` cross (`0.38s` fade-out) + `counts.laneSparks` sparks bursting outward along all 4 lanes!
5. `G05PushUpBackPlate`:
   - Update overhead badge plate count (`PLATES 1/3`, `2/3`, `3/3`).
   - Play `"BossPushUpPlateClang"` (Global2D).
   - Spawn `counts.plateSparks` gold/crimson metallic clang sparks above `(originX, floorY + 4.5, originZ)` (`0.55s`).
   - If `packet.crushed == true`: clear telegraph strips immediately and trigger `deps.banner("BossG05Crush")`; else trigger `deps.banner("BossG05BackPlate")` (on `backPlates == 1` or `2`).
6. `G05PushUpCrush`:
   - Clear telegraph strips & overhead badge.
   - Play `"BossPushUpCrush"` (Global2D).
   - Spawn an expanding gold crush ring + `counts.crushDebris` red/gold plate-scatter sparks arcing outward from `(originX, floorY + 2.5, originZ)` (`0.85s`).
7. `G05PushUpFinisher`:
   - Clear telegraph strips & overhead badge.
   - If `packet.isPulse ~= true`: trigger `deps.banner("BossG05Finisher")` and spawn a `28`-stud warning ring at `(originX, floorY + 0.25, originZ)` (`0.55s`).
   - If `packet.isPulse == true`: play `"BossPushUpFinisherPulse"` (Global2D) and expand a bright orange-gold chest-pump shock ring to `28` studs (`0.45s`).
8. `G05PushUpEnd`:
   - Clear ALL G05 transient visuals (landing ring, telegraph strips, overhead badge, pulse rings) immediately.
   - If `packet.reason == "Completed"`, trigger `deps.banner("BossG05Completed")`.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/BossGymComedyPresentation.spec.luau` verifies all 6 G05 EN+KO localization entries (`WildHunter.csv` + `LocalizationKeys.luau`), all 5 G05 `SoundDataSheet.txt` cues (`115..119`), `shouldPreemptCallout` G05 non-overlap priority (`BossG05Spawn`/`BossG05BackPlate`/`BossG05Finisher`/`BossG05Completed` vs `BossG05Crush`), and `resolvePushUpVfxCounts` budgets (normal + reducedVfx).
- [ ] `scripts/sync-content.ps1 -LocalizationOnly` and `scripts/sync-content.ps1 -TablesOnly` ran cleanly (no stale generated files).
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-299.md and docs/tasks/TASK-300.md, and implement strictly within TASK-300's Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (especially DungeonRuntimeDomain, DungeonRuntimeAdapter, BossCombatFSM, CheatRules, BossTelegraphController, BossCutsceneDriver, BossCombatOverlay, or any lobby/Pen files).
Never hand-edit generated files (WildHunter.rojo.csv, LocalizationKeys.luau, SoundDataSheet.txt): edit WildHunter.csv (append 6 G05 keys and update Cheat.TriggerGymComedy.Desc/P1 to include G05) and SoundDataSheet.xlsx (IDs 115..119), then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` and `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Keep all G05 transient state inside a single module-level table (`g05State`) in BossGymComedyVfx.luau to stay well below Luau's 200-local register limit.
Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossGymComedy -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-300.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
