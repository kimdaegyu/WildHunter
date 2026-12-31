# TASK-279: G02 Ego Mirror HUD Callout, EN+KO Localization, Sparkle/Shatter VFX & SFX Wiring

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(EN+KO localization CSV sync, `SoundDataSheet.xlsx` SFX cues, `BossTelegraphController` sparkle/heart/shard VFX, `DungeonHudController` non-overlapping callouts, and Lune contract tests)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (verify.ps1 exit 0; 1302/1302 tests)
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Wire player-facing **G02: Ego Mirror** presentation on the client — EN+KO callout localization, SFX cues, one-beat-delayed sparkle/heart bursts during boss flexing, non-colliding `EgoMirrorShard` shatter burst VFX, and non-overlapping HUD callouts — driven strictly by the server packets implemented in `TASK-278`.

## 2. Scope & Files
### Create / Modify
- `src/localization/WildHunter.csv` *(append 4 EN+KO G02 keys, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` — NEVER hand-edit `WildHunter.rojo.csv` or `LocalizationKeys.luau`)*
- `src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx` *(append 3 G02 SFX rows `92..94`, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` — NEVER hand-edit `SoundDataSheet.txt`)*
- `src/ReplicatedStorage/Shared/Rules/BossGymComedyRules.luau` *(add 2 small pure presentation helpers: `shouldPreemptCallout(activeCalloutName, incomingCalloutName)` and `resolveMirrorVfxCounts(reducedVfx)` so HUD priority & VFX budgets are unit-testable in Lune)*
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau` *(register `BossG02Mirror`, `BossG02MirrorNoTail`, `BossG02Shatter` in `CALLOUT_STYLES` and respect `BossGymComedyRules.shouldPreemptCallout` so G02 callouts never overwrite `BossClimaxCombo`, `BossPartBreak`, or `BossTimerExpired`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/BossTelegraphController.luau` *(handle server packets `G02MirrorSpawn`, `G02MirrorFlexStart`, `G02MirrorFlexBeat`, `G02MirrorShatter`, `G02MirrorEnd`: play SFX cues, trigger HUD banners, spawn 1-beat sparkle/heart bursts and non-colliding ballistic `EgoMirrorShard` debris with guaranteed cleanup on expiry, reset, and `clear()`)*
- `tests/unit/BossGymComedyPresentation.spec.luau` *(NEW — Lune tests verifying all 4 EN+KO CSV & `LocalizationKeys` entries, all 3 `SoundDataSheet.txt` cues, `shouldPreemptCallout` non-overlap rules, and `resolveMirrorVfxCounts` reduced-VFX budgets)*

### Out of Scope (Do NOT touch)
- `DungeonRuntimeDomain.luau`, `DungeonRuntimeAdapter.luau`, `BossCombatFSM.luau` (`TASK-278` already DONE)
- `ConstDataSheet.xlsx` or `BossClipTimingConfig.luau` (`TASK-277` already DONE)
- `BossCombatOverlay.luau` (existing `BurstBanner` already automatically shows `Groggy` when G02 shatter enters `KnockedDown` + `GroggyExpose`!)
- Any lobby / Pen / CompanionGradeVisual / Environment files
- Roblox Studio prefabs (`TASK-276` already DONE) or `default.project.json`

## 3. Reference
- Server packet contract emitted by `TASK-278` (`src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`):
  - `G02MirrorSpawn`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, mirrorScale, showTailHint }`
  - `G02MirrorFlexStart`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, showTailHint }`
  - `G02MirrorFlexBeat`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, beatCount }`
  - `G02MirrorShatter`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, mirrorScale }`
  - `G02MirrorEnd`: `{ kind, resetSeq, castId, stageId = 0, seq, originX, originZ, floorY, reason }`
- Mirrored shard prefab (`TASK-276` + `PrefabRegistry`): `ReplicatedStorage.Prefabs.GymProps.EgoMirrorShard` (1.4 × 1.8 × 0.201 studs, all parts non-colliding; fall back cleanly to a simple sky-blue non-colliding `Part` if absent).
- Responsive UI rules: `docs/UI_GUIDELINES.md` (use existing `BossCallout` slot in `DungeonHudController`; never place UI in mobile bottom-right `Y >= 0.66`; all 3D `BillboardGui`s use stud-scaled `UDim2.fromScale`).

## 4. Specification & Data Contracts

### A. Localization (`src/localization/WildHunter.csv`)
Append these 4 rows and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly`:

| Key | Source (EN) | ko (KO) |
|---|---|---|
| `Boss.Callout.G02.Mirror` | `Boss is flexing! Smash the mirror or strike the Tail!` | `거울 보며 근육 자랑 중! 거울을 깨거나 꼬리를 노려라!` |
| `Boss.Callout.G02.MirrorNoTail` | `Boss is flexing! Smash the mirror to topple it!` | `거울 보며 근육 자랑 중! 거울을 깨서 넘어뜨려라!` |
| `Boss.Callout.G02.Shatter` | `Mirror shattered! Boss is devastated!` | `거울이 깨졌다! 보스가 충격을 받아 쓰러졌다!` |
| `Boss.Gimmick.EgoMirror` | `Ego Mirror` | `자아도취 거울` |

### B. Audio Cues (`src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx`)
Append 3 rows (IDs `92..94`) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`:

| Id | Key | Category | SpatialMode | AssetId | Volume | PlaybackSpeedMin | PlaybackSpeedMax | Looped | Cooldown | MaxConcurrent | Priority | MinDist | MaxDist | FadeIn | FadeOut | MaxDuration | Enabled | Note |
|---:|---|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| `92` | `BossMirrorAppear` | `Combat` | `World3D` | `rbxassetid://9119902088` | `0.85` | `1.35` | `1.45` | `0` | `0.2` | `2` | `86` | `18` | `160` | `0` | `0.1` | `1.8` | `1` | G02 Ego Mirror sparkle spawn chime |
| `93` | `BossMirrorSparkle` | `Combat` | `World3D` | `rbxassetid://9119144736` | `0.55` | `1.45` | `1.55` | `0` | `0.15` | `2` | `78` | `16` | `150` | `0` | `0.08` | `0.9` | `1` | G02 flex pose beat sparkle pop |
| `94` | `BossMirrorShatter` | `Combat` | `Global2D` | `rbxassetid://9114863539` | `0.95` | `1.15` | `1.25` | `0` | `0.15` | `2` | `92` | `0` | `0` | `0` | `0.12` | `2.2` | `1` | G02 Ego Mirror shatter crash |

### C. Pure Presentation Helpers (`BossGymComedyRules.luau`)
```luau
export type MirrorVfxCounts = {
	sparkleHearts: number,
	shatterShards: number,
}

-- Returns false when an incoming low-priority G02 callout (BossG02Mirror / BossG02MirrorNoTail)
-- would overwrite a higher-priority active callout (BossClimaxCombo, BossPartBreak, BossTimerExpired).
function BossGymComedyRules.shouldPreemptCallout(activeName: string?, incomingName: string): boolean

-- Normal: { sparkleHearts = 6, shatterShards = 12 }; reducedVfx = true: { sparkleHearts = 3, shatterShards = 6 }.
function BossGymComedyRules.resolveMirrorVfxCounts(reducedVfx: boolean?): MirrorVfxCounts
```

### D. HUD Callouts (`DungeonHudController.client.luau`)
- Add `BossG02Mirror` (`Keys.Boss_Callout_G02_Mirror`, sky-blue `Color3.fromRGB(56, 189, 248)`, `durationSec = 3.2`), `BossG02MirrorNoTail` (`Keys.Boss_Callout_G02_MirrorNoTail`, sky-blue `Color3.fromRGB(56, 189, 248)`, `durationSec = 3.2`), and `BossG02Shatter` (`Keys.Boss_Callout_G02_Shatter`, `goldColor`, `durationSec = 2.6`) to `CALLOUT_STYLES`.
- Track the currently visible callout name (cleared when callout hides) and consult `BossGymComedyRules.shouldPreemptCallout(activeCalloutName, name)` before replacing a visible callout.

### E. Client VFX & SFX (`BossTelegraphController.luau`)
Handle the 5 G02 packets inside `onPacket` (validating finite `originX`, `originZ`, `floorY` and cleaning up all transient VFX instances in `clear()` / on `G02MirrorEnd` / on encounter reset):
1. `G02MirrorSpawn`:
   - Play `"BossMirrorAppear"` at `Vector3.new(originX, floorY + 6, originZ)`.
   - Show brief sky-blue/white sparkle flash at mirror center (`VFX_Origin` height `floorY + 7.2 * scale`).
   - Trigger `Gimmick.banner(if packet.showTailHint == true then "BossG02Mirror" else "BossG02MirrorNoTail")`.
2. `G02MirrorFlexStart`:
   - No duplicate banner if `G02MirrorSpawn` already ran for the same `seq`; if a late-joining client has not seen `seq`, trigger the banner once.
3. `G02MirrorFlexBeat`:
   - Play `"BossMirrorSparkle"` at `Vector3.new(originX, floorY + 7, originZ)`.
   - Spawn `counts.sparkleHearts` lightweight rising sparkle/heart floating sprites (e.g., stud-scaled `BillboardGui` or glowing star/heart `Part`s, `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false`) fanning upward around the mirror/boss and fading cleanly over `0.95s` (auto-cleaned on expiry or `clear()`).
4. `G02MirrorShatter`:
   - Play `"BossMirrorShatter"` (Global2D).
   - Trigger `Gimmick.banner("BossG02Shatter")`.
   - Spawn `counts.shatterShards` visual-only mirror shards cloned from `ReplicatedStorage.Prefabs.GymProps.EgoMirrorShard` (with a simple sky-blue neon/smooth-plastic beveled `Part` fallback if missing).
   - Every shard part MUST have `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false` (NEVER blocks player movement).
   - Animate shards outward/upward along deterministic ballistic arcs + spin + transparency fade over `1.0s` inside the existing controller step loop and destroy cleanly at `1.0s` (or immediately on `clear()`).
5. `G02MirrorEnd`:
   - Clear any active G02 ambient sparkle VFX (let active shatter debris finish its short `1.0s` fade unless `clear()` is called).

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/BossGymComedyPresentation.spec.luau` verifies all 4 EN+KO localization entries (`WildHunter.csv` + `LocalizationKeys.luau`), all 3 `SoundDataSheet.txt` SFX cues (`BossMirrorAppear`, `BossMirrorSparkle`, `BossMirrorShatter`), `shouldPreemptCallout` non-overlap priority, and `resolveMirrorVfxCounts` budgets.
- [ ] `scripts/sync-content.ps1 -LocalizationOnly` and `scripts/sync-content.ps1 -TablesOnly` ran cleanly (no stale generated files).
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content check + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-279.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (especially DungeonRuntimeDomain, DungeonRuntimeAdapter, BossCombatFSM, BossCombatOverlay, or any lobby/Pen files).
Never hand-edit generated files (WildHunter.rojo.csv, LocalizationKeys.luau, SoundDataSheet.txt): edit WildHunter.csv and SoundDataSheet.xlsx, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` and `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter BossGymComedy -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-279.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
