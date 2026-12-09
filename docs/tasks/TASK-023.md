# TASK-023: M5-F5 Shared CameraShakeDriver, Boss Event Callouts & Mobile Reduced-VFX Scaling

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Status**: DONE
- **Pillar**: BossAction / HackAndSlash / Idle (Milestone M5-F5 — Closing Remaining M5 Combat Feel & Mobile Reduced-VFX Polish)

## 1. Goal (1-2 sentences)
Extract a single-sourced `CameraShakeDriver` so both `CombatController` (hits/evade/damaged) and `DungeonHudController` (`BossPartBreak`, `BossStun`, `BossKnockdown`) drive damped `humanoid.CameraOffset` cleanly without conflict, add localized Style 1 Boss Event Callout banners (`PART BROKEN!`, `BOSS STUNNED!`, `BOSS KNOCKED DOWN!`), and wire `ClientSettingsStore.get().reducedVfx` into `FieldMobController` (hit flash & loot popup density) and 1F Lobby Capture Cage `ParticleEmitter`s (`WildHunterLobby`).

## 2. Scope & Files
### Create
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/CameraShakeDriver.luau`
  - Shared client camera shake owner backed by `CombatFeelRules` and `ClientSettingsStore` (`trigger`, `step`, `reset`, `cleanup`).

### Modify
- `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau`
  - Add `bossCalloutOffsetY = 242`, `bossCalloutWidth = 460`, `bossCalloutHeight = 46` to `ResponsiveUiRules.DUNGEON_HUD` and `bossCallout: Rect` to `DungeonHudLayout` / `computeDungeonHudLayout(metrics)`.
- `tests/unit/ResponsiveUiRules.spec.luau`
  - Assert `dungeon.bossCallout` stays inside canvas bounds and never overlaps `bossHud` or any Lobby, Combat, Dungeon, Equipment, Pen Roster, or Settings HUD cluster across all 10 `DEVICES`.
- `src/localization/WildHunter.csv`
  - Add 3 Boss Event Callout keys (`Boss.Callout.PartBreak`, `Boss.Callout.Stunned`, `Boss.Callout.KnockedDown`) in EN + KO, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` to sync `WildHunter.rojo.csv` and `LocalizationKeys.luau`.
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
  - Delegate `triggerShake`, `stepShake`, and `resetCameraOffset` to `CameraShakeDriver` (keeping hitstop, damage/evade popups, and sound behavior identical).
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau`
  - Trigger `CameraShakeDriver.trigger(event)` for every `event` in `delta.feedbackEvents` (`BossPartBreak`, `BossStun`, `BossKnockdown`) and display a transient (`2.2s` token-guarded) localized Style 1 callout pill positioned via `DUNGEON_HUD.bossCallout*`.
- `src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau`
  - Read `ClientSettingsStore.get().reducedVfx`: when `true`, skip mob hit-flash (`flashUntil`) and cap stacked loot popup lines to `math.max(1, SettingsRules.effectiveVfxCount(#lines, true))` (keeping highest-priority lines — e.g. Accessories / Capture Cages — when capped).
- `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau`
  - Subscribe to `ClientSettingsStore.onChanged` and watch `Workspace:FindFirstChild("WildHunterLobby")` `ParticleEmitter` descendants under `CaptureCage` models so toggling `reducedVfx` ON ↔ OFF dynamically scales `emitter.Rate` via `SettingsRules.effectiveVfxRate(baseRate, reducedVfx)` (storing original rate once in a `"BaseRate"` attribute so toggling OFF restores the exact original rate).

### Out of Scope (Do NOT touch)
- Pure rules (`CombatFeelRules`, `SettingsRules`, `AudioZoneRules`, `SoundVoiceBudget`, `BossCombatFSM`).
- Server adapters (`IdleLoopAdapter`, `DungeonRuntimeAdapter`, `CombatRuntimeAdapter`, `EquipmentRuntimeAdapter`, `SettingsRuntimeAdapter`), `DataConfig.luau`, `RemoteNames.luau`, `.xlsx` data sheets.
- `SoundManager.luau`, `ClientSettingsStore.luau`, `SettingsController.client.luau`, `EquipmentHudController.client.luau`, `PenRosterController.client.luau`.

## 3. Architecture & Safety Constraints
- Every created/modified Luau file MUST begin with `--!strict` and pass `stylua` + `selene` with zero warnings.
- **Single Owner of `humanoid.CameraOffset`**: Only `CameraShakeDriver.step(dt, humanoid)` and `CameraShakeDriver.reset(humanoid)` write `humanoid.CameraOffset`, and `CameraShakeDriver` immediately resets `CameraOffset = Vector3.zero` when `cameraShake` is toggled OFF in Settings, when shake finishes, on respawn, or on `cleanup()`.
- **Zero Hardcoded UI Strings & Style 1 Only**: The Boss Event Callout pill in `DungeonHudController.client.luau` MUST use `Localization` + `LocalizationKeys` (updating live on `Localization.onChanged` while visible) and `UIThemeTokens` / `UITheme` colors (never ad-hoc `Color3.fromRGB`).
- **Safe `ParticleEmitter` Scaling**: Never hardcode emitter base rates; cache each `CaptureCage` `ParticleEmitter`'s original `Rate` in `emitter:SetAttribute("BaseRate", emitter.Rate)` on first sight (only if `GetAttribute("BaseRate") == nil`), then apply `SettingsRules.effectiveVfxRate(baseRate, settings.reducedVfx)`. Handle newly spawned cages via `DescendantAdded` on `WildHunterLobby` (and disconnect all listeners on `script.Destroying`).

## 4. Specification & Contracts

### 4.1 `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau`
```luau
export type DungeonHudLayout = {
	topLeftAction: Rect,
	bossHud: Rect,
	bossCallout: Rect,
	floorModal: Rect,
}

ResponsiveUiRules.DUNGEON_HUD = {
	topLeftMarginX = 24,
	topLeftMarginY = 14,
	topLeftWidth = 220,
	topLeftHeight = 56,
	bossHudOffsetY = 98,
	bossHudWidth = 760,
	bossHudHeight = 134,
	bossCalloutOffsetY = 242, -- 10px below bossHud (98 + 134 + 10)
	bossCalloutWidth = 460,
	bossCalloutHeight = 46,
	floorModalWidth = 1120,
	floorModalHeight = 760,
}
```
- `bossCallout`: anchored `(0.5, 0)` at `posScale = (0.5, 0)`, `posOffset = (0, cfg.bossCalloutOffsetY)`, `size = (cfg.bossCalloutWidth, cfg.bossCalloutHeight)`.

### 4.2 `src/localization/WildHunter.csv` (Add EN + KO Keys)
| Key | `Source` (`en-us`) | `ko` |
|---|---|---|
| `Boss.Callout.PartBreak` | `PART BROKEN!` | `부위 파괴!` |
| `Boss.Callout.Stunned` | `BOSS STUNNED!` | `보스 기절!` |
| `Boss.Callout.KnockedDown` | `BOSS KNOCKED DOWN!` | `보스 다운!` |

Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` after editing `WildHunter.csv`.

### 4.3 `src/StarterPlayer/StarterPlayerScripts/Client/Systems/CameraShakeDriver.luau`
```luau
local CameraShakeDriver = {}

function CameraShakeDriver.trigger(event: CombatFeelRules.FeedbackEvent): ()
function CameraShakeDriver.step(dt: number, humanoid: Humanoid?): ()
function CameraShakeDriver.reset(humanoid: Humanoid?): ()
function CameraShakeDriver.cleanup(): ()
```
Behavior:
- Tracks module-local `activeShake: CombatFeelRules.ActiveShake?`, `lastHumanoid: Humanoid?`, `wasShaking: boolean`, and `stopSettingsWatch`.
- Watches `ClientSettingsStore.onChanged`: if `nextSettings.cameraShake == false`, calls `CameraShakeDriver.reset(lastHumanoid)`.
- `trigger(event)`: reads `settings = ClientSettingsStore.get()`, computes `impulse = CombatFeelRules.getShakeImpulse(event, settings.cameraShake, settings.reducedVfx)`, merges `activeShake = CombatFeelRules.mergeShake(activeShake, impulse)`.
- `step(dt, humanoid)`:
  - If `humanoid ~= nil and humanoid ~= lastHumanoid`: resets previous `lastHumanoid.CameraOffset = Vector3.zero` if `wasShaking`, updates `lastHumanoid = humanoid`.
  - Advances `local nextShake, offset = CombatFeelRules.stepShake(activeShake, dt); activeShake = nextShake`.
  - If `humanoid ~= nil`:
    - If `activeShake ~= nil`: writes `humanoid.CameraOffset = Vector3.new(offset, offset * 0.45, 0)`, sets `wasShaking = true`.
    - Else if `wasShaking`: writes `humanoid.CameraOffset = Vector3.zero`, sets `wasShaking = false`.
- `reset(humanoid)`: clears `activeShake = nil`, resets `CameraOffset = Vector3.zero` on `lastHumanoid` and optional `humanoid` (if `Parent ~= nil`), sets `wasShaking = false`.
- `cleanup()`: disconnects `stopSettingsWatch`, calls `reset(nil)`, clears `lastHumanoid = nil`.

### 4.4 `DungeonHudController.client.luau` (Boss Shake + Callout Pill)
- Create a centered Style 1 `SurfaceCard` pill (`calloutPill`, `Visible = false`, positioned at `UDim2.new(0.5, 0, 0, hud.bossCalloutOffsetY)`, `AnchorPoint = Vector2.new(0.5, 0)`, `Size = UDim2.fromOffset(hud.bossCalloutWidth, hud.bossCalloutHeight)`) with a bold stroked `TextLabel`.
- Map `FeedbackEvent` -> `{ key, accentColor }`:
  - `"BossPartBreak"` -> `LocalizationKeys.Boss_Callout_PartBreak`, `goldColor` (`AccentGold`)
  - `"BossStun"` -> `LocalizationKeys.Boss_Callout_Stunned`, `cyanColor` (`AccentCyan`)
  - `"BossKnockdown"` -> `LocalizationKeys.Boss_Callout_KnockedDown`, `amberColor` (`AccentAmber`)
- When `delta = AudioZoneRules.detectBossTransitionCues(prevBossSnapshot, nextBossSnapshot)` runs:
  - Play each cue in `delta.sfxCues` (existing behavior).
  - For each `event` in `delta.feedbackEvents`:
    - Call `CameraShakeDriver.trigger(event :: CombatFeelRules.FeedbackEvent)`.
  - If `#delta.feedbackEvents > 0`: show the highest-priority event (`delta.feedbackEvents[1]`, since `AudioZoneRules` orders `BossPartBreak -> BossStun -> BossKnockdown`) in `calloutPill` for `2.2s` (token-guarded `task.delay`, hidden immediately if player leaves boss zone or boss disappears).
  - Re-render `calloutLabel.Text` on `Localization.onChanged` while `calloutPill.Visible`.

### 4.5 `FieldMobController.client.luau` & `IdleHudController.client.luau` (Reduced VFX)
- **`FieldMobController.client.luau`**:
  - When updating mob HP drop (`hp < lastHp`): only set `visual.flashUntil = now + FLASH_SEC` if `not ClientSettingsStore.get().reducedVfx`.
  - In `onLoot`: build `lines` with high-priority rare drops first (`accessory`, `placedEggIds`, `penFullEggIds`, then `items`, then `hunterExp`), and if `ClientSettingsStore.get().reducedVfx` is `true`, trim `lines` to at most `math.max(1, SettingsRules.effectiveVfxCount(#lines, true))` entries before calling `showLootLines(...)`.
- **`IdleHudController.client.luau`**:
  - Add a lightweight `CaptureCage` VFX scaler:
    - Helper `isUnderCaptureCage(inst: Instance): boolean` walks parents up to `WildHunterLobby` checking `ancestor.Name == "CaptureCage"`.
    - Helper `applyEmitterQuality(emitter: ParticleEmitter, reducedVfx: boolean)` caches original `Rate` in `BaseRate` attribute once and sets `emitter.Rate = SettingsRules.effectiveVfxRate(baseRate, reducedVfx)`.
    - Helper `applyLobbyVfxQuality(reducedVfx: boolean)` scans existing `ParticleEmitter`s under `WildHunterLobby` matching `isUnderCaptureCage`.
    - Watch `Workspace.ChildAdded` (if `WildHunterLobby` streams in late) + `lobby.DescendantAdded` for new `CaptureCage` `ParticleEmitter`s, plus `ClientSettingsStore.onChanged` to reapply immediately on toggle. Disconnect all watchers on `script.Destroying`.

## 5. Edge Cases to Verify
- `ResponsiveUiRules.spec.luau` confirms `dungeon.bossCallout` stays in bounds and has zero overlap with `dungeon.bossHud` or any other HUD cluster across all 10 `DEVICES`.
- `CameraShakeDriver`: toggling `cameraShake = false` mid-shake immediately snaps `humanoid.CameraOffset` back to `Vector3.zero`; respawn and teardown leave `CameraOffset == Vector3.zero`.
- `DungeonHudController`: switching `English` ↔ `한국어` while a Boss Callout is visible updates the callout text immediately; leaving the Boss Arena hides any active callout cleanly.
- `FieldMobController`: with `reducedVfx = true`, a 1-line drop (`EXP` only) still renders 1 line (`math.max(1, ...)`), while a 4-line multi-drop compacts to 2 highest-priority lines (e.g., Accessory + Capture Cage) and mob hit-flash is skipped.
- `IdleHudController`: toggling `reducedVfx` ON → OFF → ON preserves exact `BaseRate` on Capture Cage `Smoke` and `Aura` emitters without compounding `0.5 * 0.5 = 0.25`.

## 6. Acceptance Criteria (Automated Tests Only)
- [x] `ResponsiveUiRules.DUNGEON_HUD` includes `bossCallout` and passes all 10-device non-overlap assertions in `tests/unit/ResponsiveUiRules.spec.luau`.
- [x] `src/localization/WildHunter.csv` is synced via `scripts/sync-content.ps1 -LocalizationOnly` (`WildHunter.rojo.csv` + `LocalizationKeys.luau`) with zero missing EN/KO translations.
- [x] `CameraShakeDriver.luau`, `CombatController.client.luau`, `DungeonHudController.client.luau`, `FieldMobController.client.luau`, and `IdleHudController.client.luau` are `--!strict`, Style 1 compliant, zero hardcoded UI strings, and cleanly tear down all connections on destroy.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
