# TASK-283: G03 Overhead Squat HUD Callouts, EN+KO Localization, Rep Badge/Sweat/Flying-Plate VFX & SFX Wiring

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(EN+KO localization CSV sync, `SoundDataSheet.xlsx` SFX cues, `BossTelegraphController` rep counter/sweat/flying-plate VFX, `DungeonHudController` non-overlapping callouts, and Lune contract tests)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (BossGymComedy 56/56, full verification 1326/1326 across 131 files, exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Wire player-facing **G03: One More Rep (Overhead Squat)** presentation on the client — EN+KO callout localization, SFX cues, floating stud-scaled rep counter (`REP 1/5..5/5`) with late-rep sweat droplets, non-colliding ballistic `G03WeightPlate` scatter VFX on boss topple, and non-overlapping HUD callouts — driven strictly by the server packets implemented in `TASK-282`.

## 2. Scope & Files
### Create / Modify
- `src/localization/WildHunter.csv` *(append 5 EN+KO G03 keys, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` — NEVER hand-edit `WildHunter.rojo.csv` or `LocalizationKeys.luau`)*
- `src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx` *(append 4 G03 SFX rows `95..98`, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` — NEVER hand-edit `SoundDataSheet.txt`)*
- `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` *(extend `shouldPreemptCallout` so low-priority G03 banners `BossG03Squat`/`BossG03FinalRep`/`BossG03Exhausted` never overwrite `BossClimaxCombo`/`BossPartBreak`/`BossTimerExpired`, while `BossG03Topple` can preempt; add pure `resolveSquatVfxCounts(reducedVfx, platePairs)` helper)*
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau` *(register `BossG03Squat`, `BossG03FinalRep`, `BossG03Topple`, `BossG03Exhausted` in `CALLOUT_STYLES`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau` *(handle server packets `G03SquatSpawn`, `G03SquatLift`, `G03SquatRep`, `G03SquatShockwave`, `G03SquatTopple`, `G03SquatExhausted`, `G03SquatEnd`: play SFX cues, trigger HUD banners, render stud-scaled rep counter + late-rep sweat bursts + non-colliding ballistic `G03WeightPlate` scatter debris with guaranteed cleanup on expiry, reset, and `Gimmick.clear()`)*
- `tests/unit/BossGymComedyPresentation.spec.luau` *(extend with Lune tests verifying all 5 EN+KO G03 CSV & `LocalizationKeys` entries, all 4 `SoundDataSheet.txt` cues `95..98`, G03 `shouldPreemptCallout` non-overlap rules, and `resolveSquatVfxCounts` budgets)*

### Out of Scope (Do NOT touch)
- `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `BossCombatFSM.luau` (`TASK-282` already DONE)
- `ConstDataSheet.xlsx`, `BossClipTimingConfig.luau`, `DungeonTableLoader.luau` (`TASK-281` already DONE)
- `BossCutsceneDriver.luau` or `BossCombatOverlay.luau` (existing `syncBossGymProps` already tracks `GymHandSide = "BothBarbell"`, and `BurstBanner` already shows `Groggy` automatically on `GroggyExpose`!)
- Any lobby / Pen / CompanionGradeVisual / Environment files
- Roblox Studio prefabs (`TASK-280` already DONE) or `default.project.json`

## 3. Reference
- Server packet contract emitted by `TASK-282` (`src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`):
  - `G03SquatSpawn`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, barbellScale, totalReps, platePairs }`
  - `G03SquatLift`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, barbellScale, totalReps }`
  - `G03SquatRep`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, repIndex, totalReps, platePairs, barbellScale }`
  - `G03SquatShockwave`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, repIndex, totalReps, platePairs, waveTier, isFinisher }`
  - `G03SquatTopple`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, platePairs, barbellScale }`
  - `G03SquatExhausted`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, platePairs, exhaustedSec }`
  - `G03SquatEnd`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, reason, platePairs }`
- Mirrored loose-plate prefab (`TASK-280` + `PrefabRegistry`): `ReplicatedStorage.Prefabs.GymProps.G03WeightPlate` (2.40 diameter × 0.45 thickness, all parts non-colliding; fall back cleanly to a dark-iron non-colliding `Part` cylinder if absent).
- Responsive UI rules: `docs/UI_GUIDELINES.md` (use existing `BossCallout` slot in `DungeonHudController`; never place UI in mobile bottom-right `Y >= 0.66`; all 3D `BillboardGui`s MUST use stud-scaled `UDim2.fromScale` — NEVER `UDim2.fromOffset`).

## 4. Specification & Data Contracts

### A. Localization (`src/localization/WildHunter.csv`)
Append these 5 rows and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly`:

| Key | Source (EN) | ko (KO) |
|---|---|---|
| `Boss.Callout.G03.Squat` | `Boss is overloading squats! Jump/dodge waves & strike its legs!` | `보스가 무리한 스쿼트 시작! 충격파를 넘고 다리를 노려라!` |
| `Boss.Callout.G03.FinalRep` | `Final Rep! Heavy shockwave incoming!` | `마지막 1회! 거대한 마무리 충격파가 온다!` |
| `Boss.Callout.G03.Topple` | `Overload topple! Plates scattered — strike now!` | `스쿼트 저지 성공! 원판이 흩어지며 엉덩방아를 찧었다!` |
| `Boss.Callout.G03.Exhausted` | `All reps done — boss is catching its breath!` | `5회 완주! 보스가 잠깐 숨을 고르고 있다!` |
| `Boss.Gimmick.OverloadBarbell` | `Overload Barbell` | `과적 바벨` |

### B. Audio Cues (`src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx`)
Append 4 rows (IDs `95..98`) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`:

| Id | Key | Category | SpatialMode | AssetId | Volume | PlaybackSpeedMin | PlaybackSpeedMax | Looped | Cooldown | MaxConcurrent | Priority | MinDist | MaxDist | FadeIn | FadeOut | MaxDuration | Enabled | Note |
|---:|---|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| `95` | `BossBarbellDrop` | `Combat` | `World3D` | `rbxassetid://9114863539` | `0.88` | `0.78` | `0.86` | `0` | `0.2` | `2` | `86` | `18` | `160` | `0` | `0.12` | `1.8` | `1` | G03 overload barbell ground drop thud |
| `96` | `BossBarbellClank` | `Combat` | `World3D` | `rbxassetid://9119902088` | `0.72` | `0.92` | `1.04` | `0` | `0.15` | `2` | `80` | `16` | `150` | `0` | `0.08` | `1.0` | `1` | G03 weight plate pair added clank |
| `97` | `BossSquatWave` | `Combat` | `World3D` | `rbxassetid://9114863539` | `0.82` | `0.90` | `1.02` | `0` | `0.15` | `3` | `85` | `18` | `170` | `0` | `0.12` | `1.6` | `1` | G03 squat bottom shockwave release |
| `98` | `BossSquatTopple` | `Combat` | `Global2D` | `rbxassetid://9114863539` | `0.96` | `1.08` | `1.18` | `0` | `0.15` | `2` | `92` | `0` | `0` | `0` | `0.15` | `2.4` | `1` | G03 boss topple and scattering plates crash |

### C. Pure Presentation Helpers (`BossGymComedyRules.luau`)
```luau
export type SquatVfxCounts = {
	sweatDrops: number,
	scatterPlates: number,
}

-- Extend LOW_PRIORITY_COMEDY_CALLOUTS inside shouldPreemptCallout to include:
--   BossG02Mirror, BossG02MirrorNoTail, BossG03Squat, BossG03FinalRep, BossG03Exhausted
-- (BossG02Shatter and BossG03Topple remain allowed to preempt.)

-- Normal: { sweatDrops = 6, scatterPlates = math.clamp(pairs * 2, 2, 10) }
-- reducedVfx = true: { sweatDrops = 3, scatterPlates = math.clamp(pairs, 1, 5) }
-- Non-finite or nil platePairs defaults to 1.
function BossGymComedyRules.resolveSquatVfxCounts(reducedVfx: boolean?, platePairs: number?): SquatVfxCounts
```

### D. HUD Callouts (`DungeonHudController.client.luau`)
Add 4 styles to `CALLOUT_STYLES`:
- `BossG03Squat`: `Keys.Boss_Callout_G03_Squat`, amber-orange `Color3.fromRGB(251, 146, 60)`, `durationSec = 3.2`
- `BossG03FinalRep`: `Keys.Boss_Callout_G03_FinalRep`, crimson-amber `Color3.fromRGB(248, 113, 113)`, `durationSec = 2.4`
- `BossG03Topple`: `Keys.Boss_Callout_G03_Topple`, `goldColor`, `durationSec = 2.6`
- `BossG03Exhausted`: `Keys.Boss_Callout_G03_Exhausted`, sky-teal `Color3.fromRGB(56, 189, 248)`, `durationSec = 2.4`

### E. Client VFX & SFX (`BossTelegraphController.luau`)
Handle all 7 `G03Squat*` packets inside `onPacket` (validating finite `originX`, `originZ`, `floorY`, stepping active VFX inside `onRender`, and cleaning up ALL transient instances on `G03SquatEnd` / encounter reset / `Gimmick.clear()`):
1. `G03SquatSpawn`:
   - Play `"BossBarbellDrop"` at `Vector3.new(originX, floorY + 2.5, originZ)`.
   - Spawn brief dust/amber ground-impact ring flash at `(originX, floorY + 0.35, originZ)` fading over `0.45s`.
   - Trigger `Gimmick.banner("BossG03Squat")` and record `g03BannerSeq = packet.seq`.
2. `G03SquatLift`:
   - If `g03BannerSeq ~= packet.seq`, trigger `Gimmick.banner("BossG03Squat")` and record `g03BannerSeq = packet.seq`.
3. `G03SquatRep`:
   - Play `"BossBarbellClank"` at `Vector3.new(originX, floorY + 12 * scale, originZ)` with `playbackSpeed = 0.92 + math.clamp((repIndex - 1) * 0.08, 0, 0.36)`.
   - Show/update a lightweight stud-scaled `BillboardGui` (`Size = UDim2.fromScale(4.6, 1.8)`) above the boss displaying `string.format("%d / %d", repIndex, totalReps)` (color ramps white -> amber -> red on final rep), auto-expiring after `2.2s` or on `G03SquatExhausted` / `G03SquatTopple` / `G03SquatEnd`.
   - When `repIndex >= math.max(2, totalReps - 1)`, spawn `counts.sweatDrops` rising cyan sweat droplets (stud-scaled `BillboardGui` `UDim2.fromScale(0.95, 0.95)` `"💧"` or cyan neon droplets, `Anchored=true, CanCollide/CanTouch/CanQuery/CastShadow=false`) fanning outward and fading over `0.85s`.
   - When `repIndex >= totalReps`, trigger `Gimmick.banner("BossG03FinalRep")`.
4. `G03SquatShockwave`:
   - Play `"BossSquatWave"` at `Vector3.new(originX, floorY + 2, originZ)` (when `packet.isFinisher == true`, pass `volumeMult = 1.18, playbackSpeed = 0.78`). *(The expanding ring telegraph itself is already drawn via the server's standard `"Spawn"` `ExpandingJumpRing` hazard packet!)*
5. `G03SquatTopple`:
   - Clear active rep badge / sweat VFX.
   - Play `"BossSquatTopple"` (Global2D).
   - Trigger `Gimmick.banner("BossG03Topple")`.
   - Spawn `counts.scatterPlates` visual-only plates cloned from `ReplicatedStorage.Prefabs.GymProps.G03WeightPlate` (with a dark-iron `Enum.PartType.Cylinder` `Vector3.new(0.45, 2.4, 2.4)` fallback if missing).
   - Every plate part MUST have `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false` (NEVER blocks player movement).
   - Animate plates flying outward/upward along deterministic ballistic arcs (clamping `Y >= floorY + 0.35` so they bounce/skid rather than falling through the floor!) + tumble spin + fade over `1.15s`, destroying cleanly at `1.15s` or immediately on `Gimmick.clear()`.
6. `G03SquatExhausted`:
   - Clear active rep badge / sweat VFX.
   - Play `"BossBarbellDrop"` at `Vector3.new(originX, floorY + 2, originZ)` (`volumeMult = 0.7`).
   - Trigger `Gimmick.banner("BossG03Exhausted")`.
7. `G03SquatEnd`:
   - Clear ambient rep badge / sweat / flash VFX (let active topple plate debris finish its short `1.15s` fade unless `Gimmick.clear()` is called).

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/BossGymComedyPresentation.spec.luau` verifies all 5 G03 EN+KO localization entries (`WildHunter.csv` + `LocalizationKeys.luau`), all 4 G03 `SoundDataSheet.txt` cues (`95..98`), `shouldPreemptCallout` G03 non-overlap priority, and `resolveSquatVfxCounts` budgets (normal + reducedVfx + edge inputs).
- [x] `scripts/sync-content.ps1 -LocalizationOnly` and `scripts/sync-content.ps1 -TablesOnly` ran cleanly (no stale generated files).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-282.md and docs/tasks/TASK-283.md, and implement strictly within TASK-283's Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (especially DungeonRuntimeDomain, DungeonRuntimeAdapter, BossCombatFSM, BossCutsceneDriver, BossCombatOverlay, or any lobby/Pen files).
Never hand-edit generated files (WildHunter.rojo.csv, LocalizationKeys.luau, SoundDataSheet.txt): edit WildHunter.csv and SoundDataSheet.xlsx, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` and `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossGymComedy -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-283.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
