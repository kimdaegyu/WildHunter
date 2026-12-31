# TASK-287: G01 Protein Rush HUD Callouts, EN+KO Localization, Shaker/Spit-Take/Rage VFX & SFX Wiring

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(EN+KO localization CSV sync, `SoundDataSheet.xlsx` SFX cues, `BossGymComedyVfx` discovery `! -> ❤` / chase dust / gulp splashes / spit-take & flying shaker / rage aura VFX, `DungeonHudController` non-overlapping callouts, and Lune contract tests)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (PASS 1345/1345 tests; filtered BossGymComedy 75/75)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Wire player-facing **G01: Protein Rush (`단백질 폭풍 섭취`)** presentation on the client — EN+KO callout localization, SFX cues, stud-scaled `! -> ❤` discovery reaction, chase dust puffs, gulp splashes, pink spit-take spray & flying empty/full `G01ProteinShaker` ballistic VFX, pulsing pink-crimson `ProteinRage` aura ring, and non-overlapping HUD callouts — driven strictly by the server packets implemented in `TASK-286`.

## 2. Scope & Files
### Create / Modify
- `src/localization/WildHunter.csv` *(append 6 EN+KO G01 keys, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` — NEVER hand-edit `WildHunter.rojo.csv` or `LocalizationKeys.luau`)*
- `src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx` *(append 5 G01 SFX rows `99..103`, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` — NEVER hand-edit `SoundDataSheet.txt`)*
- `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` *(extend `shouldPreemptCallout` so low-priority G01 banners `BossG01Protein`, `BossG01Rage`, `BossG01Exhausted` never overwrite `BossClimaxCombo` / `BossPartBreak` / `BossTimerExpired`, while `BossG01Interrupt` can preempt; add pure `resolveProteinVfxCounts(reducedVfx)` helper)*
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau` *(register `BossG01Protein`, `BossG01Interrupt`, `BossG01Rage`, `BossG01Exhausted` in `CALLOUT_STYLES`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossGymComedyVfx.luau` *(handle all 10 `G01Protein*` packets inside `handlePacket`, step active G01 VFX inside `step`, and clean up ALL transient instances on `G01ProteinEnd` / `G01ProteinBuffEnd` / `clear()`)*
- `tests/unit/BossGymComedyPresentation.spec.luau` *(extend with Lune tests verifying all 6 EN+KO G01 CSV & `LocalizationKeys` entries, all 5 `SoundDataSheet.txt` cues `99..103`, G01 `shouldPreemptCallout` non-overlap rules, and `resolveProteinVfxCounts` budgets)*

### Out of Scope (Do NOT touch)
- `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `BossCombatFSM.luau` (`TASK-286` already DONE)
- `ConstDataSheet.xlsx`, `BossClipTimingConfig.luau`, `DungeonTableLoader.luau` (`TASK-285` already DONE)
- `BossTelegraphController.luau` *(already delegates `handlePacket`, `step`, and `clear` directly to `BossGymComedyVfx`!)*
- `BossCutsceneDriver.luau` or `BossCombatOverlay.luau` *(existing `syncBossGymProps` already tracks `GymHandSide = "Right"`, and `BurstBanner` already shows `Groggy` automatically on `GroggyExpose`!)*
- Any lobby / Pen / CompanionGradeVisual / Environment files
- Roblox Studio prefabs (`TASK-284` already DONE), `Boss.model.json`, or `default.project.json`

## 3. Reference
- Server packet contract emitted by `TASK-286` (`src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`):
  - `G01ProteinSpawn`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, shakerScale, interruptThreshold }`
  - `G01ProteinRun`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, targetX, targetZ, floorY }`
  - `G01ProteinDrink`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, shakerScale, liquidStage, drinkDurationSec, interruptThreshold }`
  - `G01ProteinGulp`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, liquidStage }`
  - `G01ProteinSpitTake`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, shakerScale, liquidStage }`
  - `G01ProteinBottleToss`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, shakerScale }`
  - `G01ProteinRage`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, rageDurationSec, rageDamageMult, rageSpeedMult }`
  - `G01ProteinExhausted`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, exhaustedSec }`
  - `G01ProteinBuffEnd`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY }`
  - `G01ProteinEnd`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, reason, liquidStage }`
- Mirrored shaker prefab (`TASK-284` + `PrefabRegistry`): `ReplicatedStorage.Prefabs.GymProps.G01ProteinShaker` (all parts non-colliding; fall back cleanly to a pink cylinder `Part` if absent when spawning flying-shaker VFX).
- Responsive UI rules: `docs/UI_GUIDELINES.md` (use existing `BossCallout` slot in `DungeonHudController`; never place UI in mobile bottom-right `Y >= 0.66`; all 3D `BillboardGui`s MUST use stud-scaled `UDim2.fromScale` — NEVER `UDim2.fromOffset`).

## 4. Specification & Data Contracts

### A. Localization (`src/localization/WildHunter.csv`)
Append these 6 rows and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly`:

| Key | Source (EN) | ko (KO) |
|---|---|---|
| `Boss.Callout.G01.Protein` | `Boss spotted a protein shake! Chase and burst it down!` | `보스가 단백질 셰이커를 발견했다! 따라가서 화력을 집중하라!` |
| `Boss.Callout.G01.Drink` | `Boss is chugging protein! Deal heavy damage to interrupt!` | `보스가 단백질 폭풍 섭취 중! 집중 공격으로 저지하라!` |
| `Boss.Callout.G01.Interrupt` | `Spit-take! Boss dropped the shaker — strike now!` | `섭취 저지 성공! 음료를 뿜으며 쓰러졌다 — 지금 공격하라!` |
| `Boss.Callout.G01.Rage` | `Protein Rush! Boss power & speed surged — watch out!` | `단백질 폭주! 보스의 공격력과 속도가 급상승했다!` |
| `Boss.Callout.G01.Exhausted` | `Protein crash! Boss is catching its breath!` | `폭주 반동! 보스가 잠깐 숨을 고르고 있다!` |
| `Boss.Gimmick.ProteinShaker` | `Protein Shaker` | `단백질 셰이커` |

### B. Audio Cues (`src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx`)
Append 5 rows (IDs `99..103`) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`:

| Id | Key | Category | SpatialMode | AssetId | Volume | PlaybackSpeedMin | PlaybackSpeedMax | Looped | Cooldown | MaxConcurrent | Priority | MinDist | MaxDist | FadeIn | FadeOut | MaxDuration | Enabled | Note |
|---:|---|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| `99` | `BossProteinSpot` | `Combat` | `World3D` | `rbxassetid://9119902088` | `0.85` | `1.22` | `1.34` | `0` | `0.2` | `2` | `86` | `18` | `160` | `0` | `0.1` | `1.6` | `1` | G01 pink protein shaker bounce and spot chime |
| `100` | `BossProteinGulp` | `Combat` | `World3D` | `rbxassetid://9119144736` | `0.68` | `0.78` | `0.94` | `0` | `0.15` | `2` | `80` | `16` | `150` | `0` | `0.08` | `0.9` | `1` | G01 rhythmic protein gulp beat |
| `101` | `BossProteinSpit` | `Combat` | `Global2D` | `rbxassetid://9114863539` | `0.96` | `1.18` | `1.28` | `0` | `0.15` | `2` | `92` | `0` | `0` | `0` | `0.15` | `2.2` | `1` | G01 chug interrupt spit-take and shaker launch |
| `102` | `BossProteinToss` | `Combat` | `World3D` | `rbxassetid://9119902088` | `0.76` | `1.05` | `1.18` | `0` | `0.15` | `2` | `82` | `16` | `150` | `0` | `0.1` | `1.2` | `1` | G01 empty shaker bottle toss |
| `103` | `BossProteinRage` | `Combat` | `Global2D` | `rbxassetid://9114863539` | `0.92` | `0.74` | `0.84` | `0` | `0.2` | `2` | `90` | `0` | `0` | `0` | `0.18` | `2.4` | `1` | G01 protein rage roar and surge |

### C. Pure Presentation Helpers (`BossGymComedyRules.luau`)
```luau
export type ProteinVfxCounts = {
	spitDroplets: number,
	gulpSplashes: number,
	chaseDustPuffs: number,
}

-- Extend LOW_PRIORITY_COMEDY_CALLOUTS inside shouldPreemptCallout to include:
--   BossG02Mirror, BossG02MirrorNoTail,
--   BossG03Squat, BossG03FinalRep, BossG03Exhausted,
--   BossG01Protein, BossG01Drink, BossG01Rage, BossG01Exhausted
-- (BossG02Shatter, BossG03Topple, and BossG01Interrupt remain allowed to preempt.)

-- Normal: { spitDroplets = 10, gulpSplashes = 4, chaseDustPuffs = 5 }
-- reducedVfx = true: { spitDroplets = 5, gulpSplashes = 2, chaseDustPuffs = 2 }
function BossGymComedyRules.resolveProteinVfxCounts(reducedVfx: boolean?): ProteinVfxCounts
```

### D. HUD Callouts (`DungeonHudController.client.luau`)
Add 5 styles to `CALLOUT_STYLES`:
- `BossG01Protein`: `Keys.Boss_Callout_G01_Protein`, hot-pink `Color3.fromRGB(244, 114, 182)`, `durationSec = 2.8`
- `BossG01Drink`: `Keys.Boss_Callout_G01_Drink`, vibrant pink-amber `Color3.fromRGB(251, 113, 133)`, `durationSec = 3.2`
- `BossG01Interrupt`: `Keys.Boss_Callout_G01_Interrupt`, `goldColor`, `durationSec = 2.6`
- `BossG01Rage`: `Keys.Boss_Callout_G01_Rage`, crimson-magenta `Color3.fromRGB(239, 68, 68)`, `durationSec = 2.8`
- `BossG01Exhausted`: `Keys.Boss_Callout_G01_Exhausted`, sky-teal `Color3.fromRGB(56, 189, 248)`, `durationSec = 2.2`

### E. Client VFX & SFX (`BossGymComedyVfx.luau`)
Handle all 10 `G01Protein*` packets inside `BossGymComedyVfx.handlePacket(packet, deps)` (validating finite `originX`, `originZ`, `floorY`, stepping active VFX inside `step(now, deps)`, and cleaning up ALL transient instances on `G01ProteinEnd` / `G01ProteinBuffEnd` / `clear()`):
1. `G01ProteinSpawn`:
   - Play `"BossProteinSpot"` at `Vector3.new(originX, floorY + 2.5, originZ)`.
   - Trigger `deps.banner("BossG01Protein")` and record `g01BannerSeq = packet.seq`.
   - Spawn a pulsing pink landing beacon ring (`Color3.fromRGB(244, 114, 182)`) at `(originX, floorY + 0.35, originZ)` lasting `1.1s` so players immediately spot the drop even across B13 braziers.
   - Spawn a stud-scaled reaction `BillboardGui` (`UDim2.fromScale(3.6, 3.6)`) above the boss root that shows `"!"` (bright amber) for the first `0.45s` and flips to `"❤"` (hot pink) with a small pop scale for the remaining `0.55s` (`! -> ❤` discovery beat!).
2. `G01ProteinRun`:
   - Spawn `counts.chaseDustPuffs` light-gray/pink-tinted dust puffs trailing behind the boss along `(originX, floorY + 1.0, originZ)` fading over `0.65s`.
3. `G01ProteinDrink`:
   - Clear discovery beacon / reaction badge.
   - Trigger `deps.banner("BossG01Drink")`.
   - Spawn a compact stud-scaled drinking overhead badge (`UDim2.fromScale(4.8, 1.8)`) above the boss showing strawberry-pink liquid pips (e.g., `"🥤 ●●●●"`) that updates on each `G01ProteinGulp` as `liquidStage` drains `4 -> 3 -> 2 -> 1`, auto-clearing on `G01ProteinSpitTake` / `G01ProteinBottleToss` / `G01ProteinEnd`.
4. `G01ProteinGulp`:
   - Play `"BossProteinGulp"` at `Vector3.new(originX, floorY + 6, originZ)`.
   - Update the drinking badge liquid pips from `packet.liquidStage`.
   - Spawn `counts.gulpSplashes` small strawberry-pink droplet particles (`Anchored=true, CanCollide/CanTouch/CanQuery/CastShadow=false`) splashing outward from near the boss's head/snout and fading over `0.55s`.
5. `G01ProteinSpitTake`:
   - Clear drinking badge.
   - Play `"BossProteinSpit"` (Global2D).
   - Trigger `deps.banner("BossG01Interrupt")`.
   - Spawn `counts.spitDroplets` ballistic bright-pink strawberry spray droplets arcing outward from the boss (`Y >= floorY + 0.35`, fading over `0.95s`).
   - Spawn 1 visual-only flying shaker (cloned from `ReplicatedStorage.Prefabs.GymProps.G01ProteinShaker` scaled to `packet.shakerScale`, or pink cylinder fallback; ALL parts `Anchored=true, CanCollide/CanTouch/CanQuery/CastShadow=false`) tumbling along a high comic ballistic arc (`1.05s`) and fading out cleanly!
6. `G01ProteinBottleToss`:
   - Clear drinking badge.
   - Play `"BossProteinToss"` at `Vector3.new(originX, floorY + 5, originZ)`.
   - Spawn 1 visual-only empty flying shaker (hide `Liquid` parts on clone!) tumbling outward along a crisp toss arc (`0.95s`), then destroying cleanly.
7. `G01ProteinRage`:
   - Play `"BossProteinRage"` (Global2D).
   - Trigger `deps.banner("BossG01Rage")`.
   - Attach/track a pulsing hot-pink/crimson ground power aura ring (`Anchored=true, CanCollide/CanTouch/CanQuery/CastShadow=false`) following `deps.findArenaBossRoot()` XZ at `floorY + 0.30` for up to `packet.rageDurationSec` (`8.0s`, cleared early on `G01ProteinExhausted` / `G01ProteinBuffEnd` / `clear()`).
8. `G01ProteinExhausted`:
   - Clear the rage aura ring immediately.
   - Trigger `deps.banner("BossG01Exhausted")`.
   - Spawn brief blue/cyan cooling sweat droplets around the boss (`0.85s`).
9. `G01ProteinBuffEnd`:
   - Clear any remaining rage aura ring cleanly.
10. `G01ProteinEnd`:
    - Clear discovery beacon, reaction badge, and drinking badge (let active flying-shaker / spit-take debris finish its short `~1.0s` fade unless `clear()` is called).

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/BossGymComedyPresentation.spec.luau` verifies all 6 G01 EN+KO localization entries (`WildHunter.csv` + `LocalizationKeys.luau`), all 5 G01 `SoundDataSheet.txt` cues (`100..104`; Id `99` is already `Common`), `shouldPreemptCallout` G01 non-overlap priority (`BossG01Protein`/`BossG01Drink`/`BossG01Rage`/`BossG01Exhausted` vs `BossG01Interrupt`), and `resolveProteinVfxCounts` budgets (normal + reducedVfx).
- [x] `scripts/sync-content.ps1 -LocalizationOnly` and `scripts/sync-content.ps1 -TablesOnly` ran cleanly (no stale generated files).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-286.md and docs/tasks/TASK-287.md, and implement strictly within TASK-287's Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (especially DungeonRuntimeDomain, DungeonRuntimeAdapter, BossCombatFSM, BossTelegraphController, BossCutsceneDriver, BossCombatOverlay, or any lobby/Pen files).
Never hand-edit generated files (WildHunter.rojo.csv, LocalizationKeys.luau, SoundDataSheet.txt): edit WildHunter.csv and SoundDataSheet.xlsx, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` and `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossGymComedy -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-287.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
