# TASK-019: M5-F3b Client Settings Modal, Budgeted SoundManager & Combat Feel Integration

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Status**: DONE
- **Pillar**: HackAndSlash / BossAction / Infra (Milestone M5-F3b — Client Settings Store & UI, Live EN/KO Switcher, Budgeted SoundManager, Hitstop, Camera Shake & Evade Feedback)

## 1. Goal (1-2 sentences)
Wire TASK-018's pure `SoundVoiceBudget`, `SettingsRules`, and `CombatFeelRules` into thin Roblox client adapters (`ClientSettingsStore`, `SoundManager`, `SettingsController`) and integrate hitstop, camera shake, Reduced-VFX, budgeted SFX cues, Evade popups, and live EN/KO language switching into `CombatController` and `Localization`.

## 2. Scope & Files
### Create
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/ClientSettingsStore.luau`
  - Shared client preferences module backed by `SettingsRules` (`get`, `patch`, `resetDefaults`, `onChanged`) that syncs `locale` to `Localization.setLocale(...)`.
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/SoundManager.luau`
  - Thin `SoundService` adapter driven by `SoundVoiceBudget` + `CombatFeelRules.getSfxPolicy` + `ClientSettingsStore` (`playCue`, `cleanup`), capping active & per-row voices and handling missing/failed assets gracefully.
- `src/StarterPlayer/StarterPlayerScripts/Client/SettingsController.client.luau`
  - Top-Right `Settings` quick button + centered Style 1 `ModalShell` (`760 × 680`, `displayOrder = 26`) with SFX/BGM volume step controls (`-10%` / `+10%`), Reduced-VFX, Damage Numbers, Camera Shake toggles, live `English` / `한국어` switcher, and Reset Defaults.

### Modify
- `src/ReplicatedStorage/Core/Localization.luau`
  - Add `Localization.setLocale(locale: string?)` with an internal manual-override guard so switching EN/KO in Settings sticks cleanly without being overwritten by the Roblox `LocaleId` watcher, and notifies all `Localization.onChanged` listeners immediately.
- `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau`
  - Add `SettingsHudLayout`, `ResponsiveUiRules.SETTINGS_HUD`, and `ResponsiveUiRules.computeSettingsHudLayout(metrics)`.
- `tests/unit/ResponsiveUiRules.spec.luau`
  - Verify `SETTINGS_HUD.openButton` (Top-Right) and `settingsModal` stay inside bounds (`<= 1280 × 860`) and never overlap any Lobby, Combat, Dungeon, Equipment, or Pen Roster HUD cluster across all 10 `DEVICES`.
- `src/localization/WildHunter.csv`
  - Add `Menu.Settings.Btn`, `Settings.*`, and `Combat.Evaded.Popup` keys (EN + KO), then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` to update `WildHunter.rojo.csv` and `LocalizationKeys.luau`.
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
  - Integrate `ClientSettingsStore`, `SoundManager`, `CombatFeelRules` (hitstop via `activeTrack:AdjustSpeed`, damped `humanoid.CameraOffset` camera shake, Reduced-VFX slash filtering, `showDamageText` toggle, localized `EVADED!` popup, budgeted combat SFX cues), and subscribe to `Localization.onChanged` for live Combat HUD re-render.

### Out of Scope (Do NOT touch)
- Pure rules/utils (`SoundVoiceBudget`, `SettingsRules`, `CombatFeelRules`, `CombatActionFSM`, `LobbyPvpRules`, `PenIdleRules`, `DamageRules`).
- Server adapters, `DataConfig.luau`, `RemoteNames.luau`, `.xlsx` data sheets, `IdleHudController`, `DungeonHudController`, `EquipmentHudController`, `PenRosterController`, or `FieldMobController`.

## 3. Architecture & Safety Constraints
- Every created/modified file MUST begin with `--!strict` and pass `stylua` + `selene` with zero warnings.
- **Zero Hardcoded UI Strings**: Every label/button in `SettingsController.client.luau` and the Evade popup in `CombatController.client.luau` MUST come from `Localization` + `LocalizationKeys` and re-render on `Localization.onChanged`.
- **Style 1 Visual System Only**: `SettingsController.client.luau` MUST use `UIThemeTokens`, `UITheme`, `ModalShell`, `PopButton`, and `ResponsiveCanvas`. Never hardcode ad-hoc `Color3.fromRGB(...)`.
- **Safe Camera Shake**: Apply damped camera shake ONLY through `humanoid.CameraOffset` (never fight Roblox's `Camera.CFrame` rotation/ShiftLock/touch camera drag) and always reset `humanoid.CameraOffset = Vector3.zero` when shake ends, on respawn, or on cleanup.
- **Graceful Audio Without Asset Spam**: `SoundManager` MUST gracefully no-op when a cue's `AssetId` is empty (`""`) or marked failed in `failedAssets`, without spamming warnings or throwing errors in Studio whitebox runs.
- **Clean Teardown**: Disconnect all connections, stop `Localization.onChanged` and `ClientSettingsStore.onChanged`, destroy UI handles/canvas, and stop active sounds on `script.Destroying`.

## 4. Specification & Contracts

### 4.1 `src/ReplicatedStorage/Core/Localization.luau`
Add exported `Localization.setLocale(locale: string?)`:
- Track module-local `local manualLocale: string? = nil`.
- If `locale == nil or locale == ""`: clear `manualLocale = nil` and fall back to automatic account/translator locale (`adoptLocale(accountLocale(resolvePlayer(nil)))`).
- Otherwise normalize via `normalizeLocale(locale)`, set `manualLocale = normalized`, and call `adoptLocale(normalized)`.
- Inside `fetchTranslator`, `watchTranslator`, and `watchPlayerLocale`, do NOT call `adoptLocale(...)` from Roblox's translator/account `LocaleId` while `manualLocale ~= nil` (preserving the player's explicit choice).

### 4.2 `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau`
```luau
export type SettingsHudLayout = {
	openButton: Rect,
	settingsModal: Rect,
}

-- Top-right Settings button symmetric with DUNGEON_HUD.topLeftAction (y = 14..70),
-- well above LOBBY_HUD.rightActionRail (y >= 258 on 1080h), plus centered 760x680 modal.
ResponsiveUiRules.SETTINGS_HUD = {
	topRightMarginX = 24,
	topRightMarginY = 14,
	topRightWidth = 220,
	topRightHeight = 56,
	modalWidth = 760,
	modalHeight = 680,
}

function ResponsiveUiRules.computeSettingsHudLayout(metrics: CanvasMetrics): SettingsHudLayout
```
- `openButton`: anchored `(1, 0)` at `posScale = (1, 0)`, `posOffset = (-topRightMarginX, topRightMarginY)`, `size = (topRightWidth, topRightHeight)`.
- `settingsModal`: anchored `(0.5, 0.5)` at `posScale = (0.5, 0.5)`, `posOffset = (0, 0)`, `size = (modalWidth, modalHeight)`.

### 4.3 `src/localization/WildHunter.csv` (Add EN + KO Keys)
| Key | `Source` (`en-us`) | `ko` |
|---|---|---|
| `Menu.Settings.Btn` | `Settings` | `설정` |
| `Settings.Modal.Title` | `Game Settings` | `게임 설정` |
| `Settings.SfxVolume.Label` | `SFX Volume` | `효과음 볼륨` |
| `Settings.BgmVolume.Label` | `BGM Volume` | `배경음 볼륨` |
| `Settings.ReducedVfx.Label` | `Reduced VFX` | `이펙트 간소화` |
| `Settings.DamageText.Label` | `Damage Numbers` | `데미지 숫자 표시` |
| `Settings.CameraShake.Label` | `Camera Shake` | `카메라 흔들림` |
| `Settings.Language.Label` | `Language` | `언어` |
| `Settings.Lang.En` | `English` | `English` |
| `Settings.Lang.Ko` | `한국어` | `한국어` |
| `Settings.Toggle.On` | `ON` | `켜짐` |
| `Settings.Toggle.Off` | `OFF` | `꺼짐` |
| `Settings.Btn.Reset` | `Reset Defaults` | `기본값 복원` |
| `Combat.Evaded.Popup` | `EVADED!` | `회피!` |

Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` after editing `WildHunter.csv`.

### 4.4 `src/StarterPlayer/StarterPlayerScripts/Client/Systems/ClientSettingsStore.luau`
```luau
local ClientSettingsStore = {}

function ClientSettingsStore.get(): SettingsRules.SettingsState
function ClientSettingsStore.patch(payload: SettingsRules.SettingsPatch): (boolean, string?)
function ClientSettingsStore.resetDefaults(): SettingsRules.SettingsState
function ClientSettingsStore.onChanged(callback: (SettingsRules.SettingsState) -> ()): () -> ()
```
- Initializes `state` from `SettingsRules.defaultSettings()`; if `string.sub(Localization.currentLocale(), 1, 2) == "ko"`, initializes `state.locale = "ko"`.
- `patch(payload)` validates via `SettingsRules.validatePatch(payload)`. If valid, updates `state = SettingsRules.applyPatch(state, validPatch)`, calls `Localization.setLocale(state.locale)` if `validPatch.locale ~= nil`, notifies all `onChanged` listeners with `SettingsRules.copySettings(state)`, and returns `(true, nil)`.
- `resetDefaults()` resets to `SettingsRules.defaultSettings()`, calls `Localization.setLocale(state.locale)`, notifies listeners, and returns a copy.

### 4.5 `src/StarterPlayer/StarterPlayerScripts/Client/Systems/SoundManager.luau`
```luau
local SoundManager = {}

function SoundManager.playCue(cueId: CombatFeelRules.SfxCueId, volumeMult: number?): boolean
function SoundManager.cleanup(): ()
```
- Uses `CombatFeelRules.getSfxPolicy(cueId)` + `SoundVoiceBudget`:
  1. Look up `policy`; return `false` if nil.
  2. Read current `settings = ClientSettingsStore.get()`; compute `finalVolume = settings.sfxVolume * policy.volumeScale * math.clamp(volumeMult or 1, 0, 2)`. Return `false` if `finalVolume <= 0`.
  3. Check `SoundVoiceBudget.allowCooldown(lastPlayedAt[policy.rowId] or -math.huge, now, policy.cooldownSec)`. Return `false` if on cooldown.
  4. Resolve playable asset row via `SoundVoiceBudget.pickPlayable(cueRow, commonFallbackRow, failedAssets)`:
     - Check optional `ReplicatedStorage:FindFirstChild("AudioAssets")` (`StringValue` named `cueId` with non-empty `Value`) first, falling back to an internal `DEFAULT_ASSETS` map (`""` by default for Studio whitebox safety so missing asset IDs cleanly return `false` without errors).
  5. Build `VoiceRef` list from active voices and call `SoundVoiceBudget.admit(activeRefs, request, CombatFeelRules.MAX_ACTIVE_VOICES, CombatFeelRules.MAX_PER_ROW_VOICES, true)`.
     - If `Action == "drop"`, return `false`.
     - If `Action == "steal"` and `VictimIndex ~= nil`, stop & destroy the victim `Sound` and remove it from active list.
  6. Spawn a `Sound` under a dedicated `SoundService` folder (`WildHunterSfx`), set `SoundId`, `Volume = finalVolume`, increment generation token, record `lastPlayedAt[policy.rowId] = now`, connect `Ended` / `Stopped` cleanup guarded by `SoundVoiceBudget.isCurrentGeneration`, and `pcall(sound.Play, sound)`.
  7. Subscribe to `ClientSettingsStore.onChanged` to live-update volume on active sounds when `sfxVolume` changes.

### 4.6 `src/StarterPlayer/StarterPlayerScripts/Client/SettingsController.client.luau`
- Mounts `ResponsiveCanvas.create(playerGui, "WildHunterSettingsHud", { displayOrder = 26, resetOnSpawn = false, replaceExisting = true })`.
- Top-Right `Settings` PopButton (`variant = "Neutral"`, anchored `(1, 0)`, position `UDim2.new(1, -hud.topRightMarginX, 0, hud.topRightMarginY)`, size `UDim2.fromOffset(hud.topRightWidth, hud.topRightHeight)`), toggling `modal:open()` / `modal:close()`.
- Centered `ModalShell` (`width = hud.modalWidth`, `height = hud.modalHeight`) containing cleanly spaced `SurfaceCard` setting rows:
  1. **SFX Volume**: Label + `-` (`-10%`) PopButton + percentage readout (`0%..100%` via `SettingsRules.volumeToPercent`) + `+` (`+10%`) PopButton.
  2. **BGM Volume**: Label + `-` (`-10%`) PopButton + percentage readout + `+` (`+10%`) PopButton.
  3. **Reduced VFX**: Label + ON/OFF PopButton (`Primary` when ON, `Neutral` when OFF).
  4. **Damage Numbers**: Label + ON/OFF PopButton.
  5. **Camera Shake**: Label + ON/OFF PopButton.
  6. **Language**: Label + `English` PopButton + `한국어` PopButton (`Reward` for active locale, `Neutral` for inactive).
  7. **Footer**: `Reset Defaults` PopButton (`Danger` / `Neutral`).
- Clicking any button plays `SoundManager.playCue("UiClick")` and applies changes via `ClientSettingsStore.patch(...)` (or `resetDefaults()`).
- Subscribes to both `ClientSettingsStore.onChanged` and `Localization.onChanged` so every label and toggle updates live.

### 4.7 `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
Wire the pure rules + shared systems cleanly into existing combat hooks:
1. **State**:
   - `local activeShake: CombatFeelRules.ActiveShake? = nil`
   - `local hitstopUntil = 0`, `local hitstopActive = false`
   - Subscribe to `Localization.onChanged` -> set `textSignature = ""` and call `updateHud()`.
2. **Helper `triggerHitstop(event: CombatFeelRules.FeedbackEvent)`**:
   - Reads `spec = CombatFeelRules.getHitstop(event, ClientSettingsStore.get().reducedVfx)`.
   - If `spec.durationSec > 0` and `activeTrack ~= nil` and `activeTrack.IsPlaying`: calls `activeTrack:AdjustSpeed(spec.timeScale)` and sets `hitstopUntil = math.max(hitstopUntil, os.clock() + spec.durationSec)`, `hitstopActive = true`.
3. **Helper `triggerShake(event: CombatFeelRules.FeedbackEvent)`**:
   - Reads `settings = ClientSettingsStore.get()`.
   - Computes `impulse = CombatFeelRules.getShakeImpulse(event, settings.cameraShake, settings.reducedVfx)` and merges via `activeShake = CombatFeelRules.mergeShake(activeShake, impulse)`.
4. **Update `onHitBroadcast(payload)`**:
   - Read `settings = ClientSettingsStore.get()`, `isLocalAttacker = body.attackerUserId == player.UserId`, `isLocalDefender = body.targetUserId == player.UserId`.
   - If `body.evaded == true`:
     - If `x, y, z` are finite and `settings.showDamageText`, show a cyan floating popup with `Localization.getText(LocalizationKeys.Combat_Evaded_Popup)` using the existing popup pool!
     - If `isLocalAttacker or isLocalDefender`: call `SoundManager.playCue("Evade")` and `triggerShake("PvpEvade")`.
     - Return.
   - Normal / Critical hit:
     - Call `showDamage(position, damage, isCrit)` ONLY when `settings.showDamageText == true`.
     - When `body.attackerUserId ~= player.UserId`: call `spawnSlash(...)` ONLY when `not settings.reducedVfx`.
     - Determine feedback event (`if isCrit then "CritHit" else "NormalHit"`) and SFX cue (`if isCrit then "HitCrit" elseif moveSlot == "Charge1" or moveSlot == "Charge2" or moveSlot == "Special" then "HitHeavy" else "HitLight"`).
     - Play `SoundManager.playCue(cue, if isLocalAttacker then 1.0 else 0.55)`.
     - If `isLocalAttacker`: call `triggerHitstop(event)` and `triggerShake(event)`.
     - If `isLocalDefender`: call `triggerShake("PlayerDamaged")`.
5. **Dodge SFX**:
   - Inside `processEvents` on `"DodgeStarted"`, call `SoundManager.playCue("Dodge")`.
6. **RenderStepped + Cleanup**:
   - Restore `activeTrack:AdjustSpeed(1)` once `hitstopActive and os.clock() >= hitstopUntil` (and reset `hitstopActive = false` in `stopTrack()`).
   - Advance `activeShake` via `local nextShake, offset = CombatFeelRules.stepShake(activeShake, dt); activeShake = nextShake`.
   - If `humanoid ~= nil`: set `humanoid.CameraOffset = if activeShake ~= nil then Vector3.new(offset, offset * 0.45, 0) else Vector3.zero` (only writing `Vector3.zero` once when transitioning back to nil so we don't clobber anything else).
   - In `cleanup()`: disconnect `Localization.onChanged`, reset `humanoid.CameraOffset = Vector3.zero` if present, clear `activeShake`, and call `SoundManager.cleanup()`.

## 5. Edge Cases to Verify
- `ResponsiveUiRules.spec.luau` verifies `SETTINGS_HUD.openButton` and `settingsModal` stay inside bounds and have zero overlap with every other HUD cluster (`lobby`, `combat`, `dungeon`, `equipment`, `penRoster`) across all 10 device profiles.
- Rapidly clicking `English` ↔ `한국어` in Settings updates ALL HUDs (`IdleHud`, `Combat`, `DungeonHud`, `EquipmentHud`, `PenRoster`, `Settings`) immediately and is NOT overwritten by Roblox's 0.5s locale poll loop.
- `SoundManager.playCue` with empty/unassigned whitebox asset IDs or `sfxVolume == 0` returns `false` silently with zero errors or warning spam.
- `CombatController` with `showDamageText == false` suppresses damage & evade popups; with `cameraShake == false` keeps `humanoid.CameraOffset == Vector3.zero`; with `reducedVfx == true` skips remote player slash VFX and halves hitstop/shake intensity.
- Character respawn or script teardown resets `humanoid.CameraOffset = Vector3.zero` and `hitstopActive = false`.

## 6. Acceptance Criteria (Automated Tests Only)
- [x] `Localization.setLocale` supports persistent manual EN/KO switching without being reverted by the translator watcher.
- [x] `ResponsiveUiRules.SETTINGS_HUD` + `computeSettingsHudLayout` pass multi-device non-overlap assertions in `tests/unit/ResponsiveUiRules.spec.luau`.
- [x] `src/localization/WildHunter.csv` is synced via `scripts/sync-content.ps1 -LocalizationOnly` (`WildHunter.rojo.csv` + `LocalizationKeys.luau`) with zero missing translations.
- [x] `ClientSettingsStore.luau`, `SoundManager.luau`, `SettingsController.client.luau`, and updated `CombatController.client.luau` are `--!strict`, Style 1 compliant, zero hardcoded UI strings, and cleanly tear down on destroy.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
