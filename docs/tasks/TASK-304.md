# TASK-304: G07 Cheat Day HUD Callouts, EN+KO Localization, Food Beacon/Buff/Belly-Slam/Tantrum VFX & SFX Wiring

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(EN+KO localization CSV sync, `SoundDataSheet.xlsx` SFX cues `120..124`, `BossGymComedyRules` callout preemption & VFX budget helpers, `BossGymComedyVfx` 3-dish pickup beacons + overhead food labels + player heal/ATK-buff burst + belly-slam 24-stud warning/shockwave + tantrum comic-rage burst, `DungeonHudController` non-overlapping callouts, and Lune presentation contract tests)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (PASS 1422/1422 tests across 131 files; filtered BossGymComedy 151/151, exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Wire player-facing **G07: Cheat Day (`음식 쟁탈전`)** presentation on the client — EN+KO callout localization, SFX cues (`120..124`), glowing `5.5`-stud pickup rings & stud-scaled overhead dish badges for all 3 dishes, crisp player heal & ATK-buff claim bursts, boss-eat & `24`-stud belly-slam warning/shockwave rings, 3/3 all-stolen tantrum comic-rage bursts, and non-overlapping HUD callouts — driven strictly by the server packets implemented in `TASK-303`.

## 2. Scope & Files
### Create / Modify
- `src/localization/WildHunter.csv` *(append 8 EN+KO G07 keys AND update `Cheat.TriggerGymComedy.Desc` / `Cheat.TriggerGymComedy.P1` to include `G07`, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` — NEVER hand-edit `WildHunter.rojo.csv` or `LocalizationKeys.luau`)*
- `src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx` *(append 5 G07 SFX rows `120..124`, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` — NEVER hand-edit `SoundDataSheet.txt`)*
- `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` *(extend `LOW_PRIORITY_COMEDY_CALLOUTS` inside `shouldPreemptCallout` to include `BossG07Spawn`, `BossG07PlayerClaim`, `BossG07BellySlam`, `BossG07Fed` while keeping `BossG07Tantrum` able to preempt; add pure `resolveCheatDayVfxCounts(reducedVfx)` helper)*
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau` *(register `BossG07Spawn`, `BossG07PlayerClaim`, `BossG07BellySlam`, `BossG07Tantrum`, `BossG07Fed` in `CALLOUT_STYLES`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossGymComedyVfx.luau` *(handle all 5 `G07CheatDay*` packets inside `handlePacket`, step active G07 VFX inside `step`, group ALL G07 runtime state into a single module-level table `g07State` to stay safely below Luau's 200-local register limit, and clean up ALL transient instances on `G07CheatDayEnd` / `clear()`)*
- `tests/unit/BossGymComedyPresentation.spec.luau` *(extend with Lune tests verifying all 8 EN+KO G07 CSV & `LocalizationKeys` entries, all 5 `SoundDataSheet.txt` cues `120..124`, G07 `shouldPreemptCallout` non-overlap rules, and `resolveCheatDayVfxCounts` budgets)*

### Out of Scope (Do NOT touch)
- `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `BossCombatFSM.luau`, `CheatRules.luau` (`TASK-303` already DONE)
- `ConstDataSheet.xlsx`, `BossClipTimingConfig.luau`, `DungeonTableLoader.luau` (`TASK-302` already DONE)
- `BossTelegraphController.luau`, `BossCutsceneDriver.luau`, `BossCombatOverlay.luau`
- Any lobby / Pen / CompanionGradeVisual / Environment files
- Roblox Studio prefabs (`TASK-301` already DONE), `Boss.model.json`, or `default.project.json`

## 3. Reference
- Server packet contract emitted by `TASK-303` (`src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`):
  - `G07CheatDaySpawn`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, foodScale, pickupRadius, foods = { { slotIndex, foodKind, x, z } } }`
  - `G07CheatDayClaim`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, slotIndex, foodKind, claimedBy, userId, playerClaimedCount, bossClaimedCount, stacks, healRatio }`
  - `G07CheatDayBellySlam`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, radius, isImpact }`
  - `G07CheatDayTantrum`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, isKnockdown, downDurationSec }`
  - `G07CheatDayEnd`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, reason }`
- Prefab visual roles (`TASK-301` Delivery Record): `G07CheatBurger`, `G07CheatPizza`, `G07CheatChicken` sit at `foodScale = 1.20` with `VFX_Steam` and `UI_Overhead` attachments.
- Responsive UI rules: `docs/UI_GUIDELINES.md` (use existing `BossCallout` slot in `DungeonHudController`; never place UI in mobile bottom-right `Y >= 0.66`; all 3D `BillboardGui`s MUST use stud-scaled `UDim2.fromScale` — NEVER `UDim2.fromOffset`).

## 4. Specification & Data Contracts

### A. Localization (`src/localization/WildHunter.csv`)
Append these 8 rows (and update `Cheat.TriggerGymComedy.Desc` & `Cheat.TriggerGymComedy.P1` to list `G02/G03/G01/G04/G06/G05/G07`), then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly`:

| Key | Source (EN) | ko (KO) |
|---|---|---|
| `Boss.Callout.G07.Spawn` | `Cheat Day feast! Grab the 3 dishes first for Heal + ATK Buff!` | `치팅데이 음식 쟁탈전! 3개 음식을 먼저 먹어 회복+공격 버프를 챙겨라!` |
| `Boss.Callout.G07.PlayerClaim` | `Dish claimed! HP healed & Cheat Day ATK Buff active!` | `음식 선점! 체력 회복 & 치팅데이 공격력 버프 발동!` |
| `Boss.Callout.G07.BellySlam` | `Boss ate the food! Watch out for the Belly Slam shockwave!` | `보스가 음식을 먹었다! 거대한 배치기 충격파를 조심하라!` |
| `Boss.Callout.G07.Tantrum` | `ALL 3 STOLEN! Boss is throwing a tantrum — strike while it's down!` | `3개 모두 빼앗겼다! 보스가 바닥에서 떼를 쓴다 — 지금 공격하라!` |
| `Boss.Callout.G07.Fed` | `Boss is stuffed and catching its breath!` | `보스가 배부르게 먹고 숨을 고른다!` |
| `Boss.Gimmick.CheatBurger` | `Cheat Burger` | `치팅 버거` |
| `Boss.Gimmick.CheatPizza` | `Cheat Pizza` | `치팅 피자` |
| `Boss.Gimmick.CheatChicken` | `Cheat Chicken` | `치팅 치킨` |

### B. Audio Cues (`src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx`)
Append 5 rows (IDs `120..124` — live table currently ends at Id `119` `BossPushUpFinisherPulse`) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`:

| Id | Key | Category | SpatialMode | AssetId | Volume | PlaybackSpeedMin | PlaybackSpeedMax | Looped | Cooldown | MaxConcurrent | Priority | MinDist | MaxDist | FadeIn | FadeOut | MaxDuration | Enabled | Note |
|---:|---|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| `120` | `BossCheatDaySpawn` | `Combat` | `Global2D` | `rbxassetid://9119902088` | `0.86` | `1.10` | `1.22` | `0` | `0.2` | `2` | `86` | `0` | `0` | `0` | `0.10` | `1.4` | `1` | G07 3-dish Cheat Day feast spawn chime |
| `121` | `BossCheatDayPlayerEat` | `Combat` | `Global2D` | `rbxassetid://9119144736` | `0.90` | `1.18` | `1.32` | `0` | `0.1` | `3` | `90` | `0` | `0` | `0` | `0.08` | `1.2` | `1` | G07 player claimed dish heal and ATK buff crunch |
| `122` | `BossCheatDayBossEat` | `Combat` | `World3D` | `rbxassetid://9114863539` | `0.86` | `0.92` | `1.04` | `0` | `0.15` | `2` | `88` | `18` | `160` | `0` | `0.10` | `1.3` | `1` | G07 boss gobbled a dish chomp |
| `123` | `BossCheatDayBellySlam` | `Combat` | `World3D` | `rbxassetid://9114863539` | `0.98` | `0.74` | `0.84` | `0` | `0.15` | `2` | `94` | `22` | `190` | `0` | `0.15` | `2.0` | `1` | G07 boss belly slam shockwave impact |
| `124` | `BossCheatDayTantrum` | `Combat` | `Global2D` | `rbxassetid://9119902088` | `0.94` | `1.35` | `1.50` | `0` | `0.15` | `2` | `94` | `0` | `0` | `0` | `0.12` | `1.8` | `1` | G07 3/3 all-stolen boss tantrum meltdown |

### C. Pure Presentation Helpers (`BossGymComedyRules.luau`)
```luau
export type CheatDayVfxCounts = {
	claimSparks: number,
	bellySlamDebris: number,
	tantrumSparks: number,
}

-- Extend LOW_PRIORITY_COMEDY_CALLOUTS inside shouldPreemptCallout to include:
--   BossG07Spawn, BossG07PlayerClaim, BossG07BellySlam, BossG07Fed
-- (BossG07Tantrum remains allowed to preempt high-priority callouts.)

-- Normal: { claimSparks = 8, bellySlamDebris = 10, tantrumSparks = 12 }
-- reducedVfx = true: { claimSparks = 4, bellySlamDebris = 5, tantrumSparks = 6 }
function BossGymComedyRules.resolveCheatDayVfxCounts(reducedVfx: boolean?): CheatDayVfxCounts
```

### D. HUD Callouts (`DungeonHudController.client.luau`)
Add 5 styles to `CALLOUT_STYLES`:
- `BossG07Spawn`: `Keys.Boss_Callout_G07_Spawn`, warm-gold `Color3.fromRGB(251, 191, 36)`, `durationSec = 2.6`
- `BossG07PlayerClaim`: `Keys.Boss_Callout_G07_PlayerClaim`, emerald `Color3.fromRGB(52, 211, 153)`, `durationSec = 2.0`
- `BossG07BellySlam`: `Keys.Boss_Callout_G07_BellySlam`, orange-red `Color3.fromRGB(249, 115, 22)`, `durationSec = 2.2`
- `BossG07Tantrum`: `Keys.Boss_Callout_G07_Tantrum`, `goldColor`, `durationSec = 2.8`
- `BossG07Fed`: `Keys.Boss_Callout_G07_Fed`, slate-sky `Color3.fromRGB(148, 163, 184)`, `durationSec = 2.0`

### E. Client VFX & SFX (`BossGymComedyVfx.luau`)
Keep ALL G07 transient state inside a single module-level table (`g07State`) so `BossGymComedyVfx.luau` stays well under Luau's 200-local register limit. All spawned parts MUST have `Anchored = true, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false`, and all `BillboardGui`s MUST use stud-scaled `UDim2.fromScale`.
Handle all 5 `G07CheatDay*` packets inside `BossGymComedyVfx.handlePacket(packet, deps)` and clean up ALL transient instances on `G07CheatDayEnd` / `clear()`:
1. `G07CheatDaySpawn`:
   - Clear any previous `g07State` visuals.
   - Play `"BossCheatDaySpawn"` (Global2D).
   - Trigger `deps.banner("BossG07Spawn")`.
   - For each entry in `packet.foods` (`slotIndex`, `foodKind`, `x`, `z`):
     - Spawn a pulsing emerald-gold pickup beacon ring (`radius = packet.pickupRadius or 5.5`) at `(x, floorY + 0.22, z)` + stud-scaled overhead dish badge (`UDim2.fromScale(5.6, 1.8)`) at `(x, floorY + 6.8, z)` showing the dish name (`"BURGER"`, `"PIZZA"`, `"CHICKEN"` or localized label) + `"HEAL + ATK"`, stored in `g07State.slots[slotIndex]`.
2. `G07CheatDayClaim`:
   - Immediately destroy & remove `g07State.slots[packet.slotIndex]` (beacon ring + overhead badge).
   - If `packet.claimedBy == "Player"`:
     - Play `"BossCheatDayPlayerEat"` (Global2D).
     - Trigger `deps.banner("BossG07PlayerClaim")`.
     - Spawn an emerald/gold rising heal+buff burst (`counts.claimSparks` sparks + expanding ring) at `(originX, floorY + 1.8, originZ)` (`0.65s`).
   - Else (`claimedBy == "Boss"`):
     - Play `"BossCheatDayBossEat"` at `(originX, floorY + 2.0, originZ)`.
     - Spawn an orange-red chomp puff at `(originX, floorY + 2.5, originZ)` (`0.55s`).
3. `G07CheatDayBellySlam`:
   - If `packet.isImpact ~= true`:
     - Trigger `deps.banner("BossG07BellySlam")`.
     - Spawn an expanding orange-red `24`-stud warning ring at `(originX, floorY + 0.22, originZ)` (`0.58s`).
   - If `packet.isImpact == true`:
     - Play `"BossCheatDayBellySlam"` at `(originX, floorY + 1.5, originZ)`.
     - Burst a bright crimson/gold `radius`-stud belly-slam shockwave ring + `counts.bellySlamDebris` arcing sparks (`0.55s`).
4. `G07CheatDayTantrum`:
   - Clear any remaining dish beacons.
   - If `packet.isKnockdown ~= true`:
     - Play `"BossCheatDayTantrum"` (Global2D).
     - Trigger `deps.banner("BossG07Tantrum")`.
     - Spawn comic crimson/gold tantrum rage sparks (`counts.tantrumSparks`) + bouncing anger-ring pulse around `(originX, floorY + 2.0, originZ)` (`1.55s`).
   - If `packet.isKnockdown == true`:
     - Spawn a gold knockdown reward ring at `(originX, floorY + 0.3, originZ)` (`0.75s`).
5. `G07CheatDayEnd`:
   - Clear ALL G07 transient visuals (`g07State.slots`, warning/shockwave rings, tantrum effects) immediately.
   - If `packet.reason == "Fed"`, trigger `deps.banner("BossG07Fed")`.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/BossGymComedyPresentation.spec.luau` verifies all 8 G07 EN+KO localization entries (`WildHunter.csv` + `LocalizationKeys.luau`), all 5 G07 `SoundDataSheet.txt` cues (`120..124`), `shouldPreemptCallout` G07 non-overlap priority (`BossG07Spawn`/`BossG07PlayerClaim`/`BossG07BellySlam`/`BossG07Fed` vs `BossG07Tantrum`), and `resolveCheatDayVfxCounts` budgets (normal + reducedVfx).
- [ ] `scripts/sync-content.ps1 -LocalizationOnly` and `scripts/sync-content.ps1 -TablesOnly` ran cleanly (no stale generated files).
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-303.md and docs/tasks/TASK-304.md, and implement strictly within TASK-304's Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (especially DungeonRuntimeDomain, DungeonRuntimeAdapter, BossCombatFSM, CheatRules, BossTelegraphController, BossCutsceneDriver, BossCombatOverlay, or any lobby/Pen files).
Never hand-edit generated files (WildHunter.rojo.csv, LocalizationKeys.luau, SoundDataSheet.txt): edit WildHunter.csv (append 8 G07 keys and update Cheat.TriggerGymComedy.Desc/P1 to include G07) and SoundDataSheet.xlsx (IDs 120..124), then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` and `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Keep all G07 transient state inside a single module-level table (`g07State`) in BossGymComedyVfx.luau to stay well below Luau's 200-local register limit.
Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossGymComedy -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-304.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
