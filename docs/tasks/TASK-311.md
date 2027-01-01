# TASK-311: Unified Boss Emote VFX/SFX/Image, Universal Prop-Spawn VFX/SFX & 150% Emote/Progress Visual Scale

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(SoundDataSheet SFX rows `130..135`, unified `bossEmoteState` overhead VFX/SFX/Image system + universal `propAppearState` spawn VFX/SFX + 150% scaling of all existing emote & progress `BillboardGui`s in `BossGymComedyVfx.luau`, and Lune presentation tests)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (PASS 1448/1448 tests across 131 files, exit 0)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Wire the unified client-side **Boss Overhead Emote** (Image via `BossEmoteUtil` with clean glyph fallback + comic pop/sparkle VFX + SFX over `1.00s` after a `0.20s` notice beat) and **Universal Prop-Spawn VFX & SFX** across all 8 gym-comedy patterns (G01–G08), and scale all existing boss emote and progress `BillboardGui`s to **150%** (`BossGymComedyRules.PRESENTATION_SCALE_MULT = 1.5`) so every comedy beat reads vividly from top-down camera.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx` *(append 6 rows IDs `130..135`, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` — NEVER hand-edit `SoundDataSheet.txt`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossGymComedyVfx.luau`:
  1. Require `ReplicatedStorage.Core.BossEmoteUtil`.
  2. Add a single module-level table `bossEmoteState` (preserving Luau's 200-local register budget) to drive the unified overhead boss emote (`0.20s` notice delay -> `Surprised` Image/VFX/SFX -> `0.35s` flip to pattern `followUpEmote` Image/VFX/SFX -> fade out at `1.20s`) triggered on ALL 8 `*Spawn` packets (`G01`..`G08`), replacing G01's legacy text-only `state.g01Reaction`.
  3. Add a single module-level table `propAppearState` to spawn universal prop-appear VFX (expanding ground ring + rising neon sparkle burst + vertical light flash) + `BossPropSpawnPop` SFX on ALL 8 `*Spawn` packets — including **every dish position** in `G07CheatDaySpawn`'s `packet.foods` array!
  4. Apply `BossGymComedyRules.scalePresentationSize(w, h)` (`1.5x`) to ALL existing emote & progress `BillboardGui`s across G01–G08 (listed exhaustively in Section 4D below).
  5. Step both `bossEmoteState` and `propAppearState` in `BossGymComedyVfx.step(dt)` and clean up all transient instances in `BossGymComedyVfx.clear()`.
- `tests/unit/BossGymComedyPresentation.spec.luau` *(extend with Lune tests verifying `SoundDataSheet.txt` cues `130..135`, `BossEmotesSlots` 1..6 coverage, `BossGymComedyRules.getPatternEmoteProfile` SFX cues matching `SoundDataSheet.txt`, and `PRESENTATION_SCALE_MULT == 1.5`)*

### Out of Scope (Do NOT touch)
- `BossGymComedyRules.luau`, `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau` (`TASK-310` already DONE)
- `assets/atlases/BossEmotes/`, `atlas-config.json`, `BossEmoteUtil.luau` (`TASK-309` already DONE)
- `DungeonHudController.client.luau`, `BossTelegraphController.luau`, `BossCutsceneDriver.luau`, `BossCombatOverlay.luau`
- `WildHunter.csv`, `ConstDataSheet.xlsx`, or any Roblox Studio prefabs

## 3. Reference
- Pure emote & scale contract (`TASK-310`): `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` (`EMOTE_NOTICE_DELAY_SEC`, `EMOTE_DURATION_SEC`, `PRESENTATION_SCALE_MULT`, `getPatternEmoteProfile`, `scalePresentationSize`)
- Emote atlas registry (`TASK-309`): `src/ReplicatedStorage/Core/BossEmoteUtil.luau` (`Ids.Surprised..Smug`, `apply(imageLabel, id)`, `hasAsset(id)`)
- Server `*Spawn` packets (`TASK-310`): All 8 `*Spawn` packets carry `patternId`, `emoteNoticeDelaySec`, `emoteDurationSec`, `bossX`, `bossZ`.
- Responsive UI rules (`docs/UI_GUIDELINES.md`): ALL 3D `BillboardGui`s MUST use stud-scaled `UDim2.fromScale(w, h)` — NEVER `UDim2.fromOffset`. ALL spawned `BasePart`s MUST have `Anchored = true, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false`.

## 4. Specification & Data Contracts

### A. Audio Cues (`src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx`)
Append 6 rows (IDs `130..135` — live table currently ends at Id `129` `BossFlexBattleCollapse`) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`:

| Id | Key | Category | SpatialMode | AssetId | Volume | PlaybackSpeedMin | PlaybackSpeedMax | Looped | Cooldown | MaxConcurrent | Priority | MinDist | MaxDist | FadeIn | FadeOut | MaxDuration | Enabled | Note |
|---:|---|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| `130` | `BossPropSpawnPop` | `Combat` | `World3D` | `rbxassetid://9119902088` | `0.86` | `1.12` | `1.24` | `0` | `0.10` | `4` | `86` | `18` | `170` | `0` | `0.08` | `1.1` | `1` | Universal gym-comedy prop appear pop chime |
| `131` | `BossEmoteSurprised` | `Combat` | `Global2D` | `rbxassetid://9119144736` | `0.88` | `1.26` | `1.36` | `0` | `0.10` | `2` | `90` | `0` | `0` | `0` | `0.06` | `0.8` | `1` | Boss overhead surprised (!) notice sting |
| `132` | `BossEmoteHappy` | `Combat` | `Global2D` | `rbxassetid://9119902088` | `0.88` | `1.18` | `1.28` | `0` | `0.10` | `2` | `90` | `0` | `0` | `0` | `0.08` | `1.0` | `1` | Boss overhead happy/love emote sparkle chime |
| `133` | `BossEmoteExcited` | `Combat` | `Global2D` | `rbxassetid://9119144736` | `0.90` | `1.08` | `1.18` | `0` | `0.10` | `2` | `90` | `0` | `0` | `0` | `0.08` | `1.0` | `1` | Boss overhead excited/joy gym prop emote |
| `134` | `BossEmoteFiredUp` | `Combat` | `Global2D` | `rbxassetid://9114863539` | `0.88` | `1.16` | `1.26` | `0` | `0.10` | `2` | `90` | `0` | `0` | `0` | `0.08` | `1.0` | `1` | Boss overhead fired-up flame emote whoosh |
| `135` | `BossEmoteSmug` | `Combat` | `Global2D` | `rbxassetid://9119902088` | `0.90` | `0.96` | `1.06` | `0` | `0.10` | `2` | `90` | `0` | `0` | `0` | `0.08` | `1.1` | `1` | Boss overhead smug/drool comedy emote fanfare |

### B. Unified Boss Overhead Emote (`bossEmoteState` in `BossGymComedyVfx.luau`)
- Triggered on ALL 8 `*Spawn` packets (`G01ProteinSpawn`, `G02MirrorSpawn`, `G03SquatSpawn`, `G04KettlebellSpawn`, `G05PushUpSpawn`, `G06TreadmillSpawn`, `G07CheatDaySpawn`, `G08FlexBattleSpawn`) via `bossEmoteState.trigger(deps, patternId, packet)`.
- Uses `BossGymComedyRules.getPatternEmoteProfile(patternId)` and packet overrides (`emoteNoticeDelaySec` default `0.20`, `emoteDurationSec` default `1.00`).
- **Positioning**: Tracks `deps.findArenaBossRoot().Position + Vector3.new(0, 7.6, 0)` every frame in `step(dt)`, falling back to `Vector3.new(packet.bossX or originX, floorY + 11.2, packet.bossZ or originZ)` if boss root is not found.
- **Timeline**:
  1. `elapsed < noticeDelaySec` (`0.00s..0.20s`): Boss is turning to notice the prop — emote hidden.
  2. `elapsed >= noticeDelaySec` (`0.20s`):
     - Play `SoundManager.playCue("BossEmoteSurprised")`.
     - Show overhead `BillboardGui` (`BossEmoteGui`) with stud size `scalePresentationSize(3.6, 3.6)` = **`(5.4, 5.4)`** (elastic pop-in `0.14s` from `3.2` -> `6.075` -> `5.4`).
     - Render `ImageLabel` via `BossEmoteUtil.apply(img, BossEmoteUtil.Ids[profile.initialEmote])` when `BossEmoteUtil.hasAsset(id)` is true; otherwise show a crisp `TextLabel` glyph fallback (`Surprised="!"`, `Joy="★"`, `Love="❤"`, `FiredUp="🔥"`, `Drool="🤤"`, `Smug="👑"`).
     - Spawn 4 radial comic burst spark parts (2 when `reducedVfx`) around the boss head in golden amber.
  3. `elapsed >= noticeDelaySec + profile.flipAtSec` (`0.55s`):
     - Play `SoundManager.playCue(profile.sfxCue)`.
     - Swap emote to `profile.followUpEmote` (`Joy` / `Love` / `FiredUp` / `Drool` / `Smug`) with elastic pop (`5.4` -> `6.075` -> `5.4`) and spawn 6 accent-colored radial sparkle parts (3 when `reducedVfx`).
  4. `elapsed >= noticeDelaySec + durationSec` (`1.20s`):
     - Cleanly destroy the emote host, `BillboardGui`, and burst parts.
- Remove/retire G01's legacy `state.g01Reaction` text badge so G01 uses `bossEmoteState` without duplicate overhead badges.

### C. Universal Prop-Spawn VFX & SFX (`propAppearState` in `BossGymComedyVfx.luau`)
- Triggered on ALL 8 `*Spawn` packets via `propAppearState.burst(deps, x, z, floorY, propScale, accentColor, playSound)`:
  - Plays `SoundManager.playCue("BossPropSpawnPop", { position = Vector3.new(x, floorY + 2.0, z) })` (when `playSound ~= false`).
  - Spawns:
    1. Expanding neon ground ring (`Cylinder`, `0.50s` lifetime, expands `2.0 * scale -> 7.5 * scale`, fades `0.25 -> 1.0`).
    2. Brief vertical light flash pillar (`Cylinder`, `0.38s` lifetime, height `9.0 * scale`, fades `0.35 -> 1.0`).
    3. 6 rising sparkle cubes (3 when `reducedVfx`, `0.55s` lifetime) bursting radially upward from `(x, floorY + 1.0, z)`.
- Call `propAppearState.burst` on:
  - `G01ProteinSpawn` (`originX, originZ`, `shakerScale`, `G01_PINK`)
  - `G02MirrorSpawn` (`originX, originZ`, `mirrorScale`, `G02_SKY`)
  - `G03SquatSpawn` (`originX, originZ`, `barbellScale`, `G03_AMBER`)
  - `G04KettlebellSpawn` (`originX, originZ`, `kettlebellScale`, `g04State.AMBER`)
  - `G05PushUpSpawn` (`originX, originZ`, `matScale * 0.65`, `Color3.fromRGB(239, 68, 68)`)
  - `G06TreadmillSpawn` (`originX, originZ`, `treadmillScale * 0.65`, `Color3.fromRGB(56, 189, 248)`)
  - `G07CheatDaySpawn` — iterate ALL entries in `packet.foods` and call `propAppearState.burst` at **each `(food.x, food.z)`** (`playSound = (i == 1)` so sound plays once cleanly while all 3 dishes burst with VFX!)
  - `G08FlexBattleSpawn` (`originX, originZ`, `podiumScale * 1.4`, `Color3.fromRGB(245, 185, 66)`)

### D. 150% Scale for ALL Existing Emote & Progress Visuals (`BossGymComedyVfx.luau`)
Use a local helper `scaledBillboardSize(w: number, h: number): UDim2` calling `BossGymComedyRules.scalePresentationSize(w, h)` (`1.5x`) on EVERY emote and progress `BillboardGui` in `BossGymComedyVfx.luau`:
1. `G02SparkleGui`: `(1.35, 1.35)` -> **`(2.025, 2.025)`**
2. `G03RepBadgeGui`: `(4.6, 1.8)` -> **`(6.9, 2.7)`**
3. `G03SweatGui`: `(0.95, 0.95)` -> **`(1.425, 1.425)`**
4. `G01ProteinDrink`: `(4.8, 1.8)` -> **`(7.2, 2.7)`**
5. `G01` floater (`spawnG01Floaters` sweat/glyph): `(0.95, 0.95)` -> **`(1.425, 1.425)`**
6. `G04` Swing badge: `(4.6, 1.8)` -> **`(6.9, 2.7)`**; OffBalance badge: `(4.8, 2.0)` -> **`(7.2, 3.0)`**
7. `G06SpeedBadgeGui`: `(6.2, 2.4)` -> **`(9.3, 3.6)`**
8. `G05RepBadgeGui`: `(7.2, 2.4)` -> **`(10.8, 3.6)`**
9. `G07FoodBadgeGui`: `(5.6, 1.8)` -> **`(8.4, 2.7)`**
10. `G08ScoreboardGui`: `(7.5, 2.4)` -> **`(11.25, 3.6)`**
11. Unified `BossEmoteGui`: base `(3.6, 3.6)` -> **`(5.4, 5.4)`** (pop peak `(6.075, 6.075)`)

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `SoundDataSheet.txt` contains all 6 new cues `130..135` (`BossPropSpawnPop`, `BossEmoteSurprised`, `BossEmoteHappy`, `BossEmoteExcited`, `BossEmoteFiredUp`, `BossEmoteSmug`) synced via `scripts/sync-content.ps1 -TablesOnly`.
- [x] `tests/unit/BossGymComedyPresentation.spec.luau` verifies all 6 new sound cues, all 8 `getPatternEmoteProfile` SFX cues exist in `SoundDataSheet.txt`, `BossEmotesSlots` covers IDs `1..6`, and `PRESENTATION_SCALE_MULT == 1.5`.
- [x] `BossGymComedyVfx.luau` compiles cleanly under `stylua` + `selene` (strictly below Luau's 200-local register limit) and cleans up `bossEmoteState` & `propAppearState` in `clear()`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.

## Delivery Record
- Appended SoundDataSheet IDs `130..135` in `SoundDataSheet.xlsx` and synced with `scripts/sync-content.ps1 -TablesOnly`.
- Wired unified `bossEmoteState` + `propAppearState` in `BossGymComedyVfx.luau` for all 8 `*Spawn` packets, retired G01 `g01Reaction`, and applied `scalePresentationSize` to the 11 BillboardGuis in Section 4D.
- `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exited 0, 1448/1448 tests passed.
- Pending Studio visual check: overhead emote image/glyph, prop-appear burst (including all 3 G07 dishes), and 150% badge readability at 40° pitch.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-309.md, docs/tasks/TASK-310.md, and docs/tasks/TASK-311.md, and implement strictly within TASK-311's Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (especially BossGymComedyRules, DungeonRuntimeDomain, DungeonRuntimeAdapter, BossEmoteUtil, WildHunter.csv, ConstDataSheet.xlsx, or any Studio prefabs).
Never hand-edit SoundDataSheet.txt: append IDs 130..135 in SoundDataSheet.xlsx and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Keep all new runtime state inside single module-level tables (`bossEmoteState` and `propAppearState`) in BossGymComedyVfx.luau so the file stays well below Luau's 200-local register limit.
Ensure ALL 8 `*Spawn` packets trigger both `bossEmoteState.trigger(...)` and `propAppearState.burst(...)` (for G07CheatDaySpawn, burst at every food's `(x, z)`), and apply `BossGymComedyRules.scalePresentationSize` (150%) to ALL 11 emote & progress BillboardGuis listed in Section 4D.
Do NOT update docs/HANDOFF.md.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossGymComedy -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-311.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
