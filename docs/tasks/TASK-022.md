# TASK-022: M5-F4b Player Settings Persistence (DataConfig Schema v3 & Server Sync)

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Status**: DONE
- **Pillar**: Infra (Milestone M5-F4b — Persistent Volume, Reduced-VFX, Damage Numbers, Camera Shake & EN/KO Locale Across Sessions)

## 1. Goal (1-2 sentences)
Persist player settings (`sfxVolume`, `bgmVolume`, `reducedVfx`, `showDamageText`, `cameraShake`, `locale`) in `DocumentService` via `DataConfig` Schema v3 (`v2 -> v3` migration) and a thin `SettingsRuntimeAdapter` + `SettingsSessionDomain`, wired into `ClientSettingsStore` so players keep their audio, VFX, camera shake, and language preferences across sessions without overwriting brand-new players' Roblox account locale.

## 2. Scope & Files
### Create
- `src/ServerScriptService/Server/Domain/SettingsSessionDomain.luau`
  - 100% pure Luau `--!strict` domain module handling locale fallback (`defaultLocaleForId`), effective settings resolution, validated patch application, default reset, and sync payload construction.
- `src/ServerScriptService/Server/Adapters/SettingsRuntimeAdapter.luau`
  - Thin server adapter wired to `IdleLoopAdapter` (`getProfile`, `updateProfile`, `onSessionReady`) and `RequestGate`, exposing `SettingsAction` / `SettingsStateSync` remotes.
- `tests/unit/SettingsSessionDomain.spec.luau`
  - Lune unit tests covering `DataConfig` Schema v3 validation, `v1 -> v2 -> v3` sequential migration, idempotency, corrupted `settings` rejection, `SettingsSessionDomain` patch/reset/locale preservation, and immutability.

### Modify
- `src/ServerScriptService/Server/Core/DataConfig.luau`
  - Add `export type ProfileSettings`, add optional `settings: ProfileSettings?` to `PlayerProfile`, bump `schemaVersion` to `3`, validate `isOptionalSettings(value.settings)` in `DataConfig.check`, and append `migrations[2]` (`migrateV2ToV3`, `backwardsCompatible = false`).
- `src/ServerScriptService/Server/Domain/IdleSessionDomain.luau`
  - Update `IdleSessionDomain.cloneProfile(profile)` to deep-copy `profile.settings` when present (preserving `nil` when absent).
- `src/ReplicatedStorage/Shared/Config/RemoteNames.luau`
  - Add `SettingsAction = "SettingsAction"` and `SettingsStateSync = "SettingsStateSync"`.
- `src/ServerScriptService/Server/ServerBootstrap.server.luau`
  - Require and call `SettingsRuntimeAdapter.init()` right after `IdleLoopAdapter.init(boot)`.
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/ClientSettingsStore.luau`
  - Connect asynchronously (`task.spawn`, never yielding on `require`) to `SettingsAction` / `SettingsStateSync`, hydrate persisted settings on join, and sync `patch` / `resetDefaults` edits with a monotonic revision guard so rapid clicks never flicker backward.
- `tests/unit/AtlasLayoutRules.spec.luau` & `tests/unit/EquipmentSessionDomain.spec.luau`
  - Update existing `schemaVersion == 2` assertions to `3` (keep v1->v2 migration assertion intact and verify v1->v2->v3 passes `DataConfig.check`).

### Out of Scope (Do NOT touch)
- `SettingsRules.luau`, `SettingsController.client.luau`, `SoundManager.luau`, `SoundTableLoader.luau`, `AudioZoneRules.luau`, `Localization.luau`.
- `IdleLoopAdapter.luau`, `EquipmentRuntimeAdapter.luau`, `CombatRuntimeAdapter.luau`, `DungeonRuntimeAdapter.luau`.
- `.xlsx` data sheets, `WildHunter.csv`, `PlayerStore.luau`.

## 3. Architecture & Safety Constraints
- **Pure Logic Boundary**: `DataConfig.luau` and `SettingsSessionDomain.luau` MUST remain 100% pure Luau with `--!strict` (ZERO `game`, `workspace`, `Players`, `RunService`, `Instance`, `task`, or `typeof`). Keep `DataConfig.luau` standalone with zero `require`s.
- **Single-Sourced Persistence**: `SettingsRuntimeAdapter` MUST read/write profiles exclusively via `IdleLoopAdapter.getProfile(userId)` and `IdleLoopAdapter.updateProfile(userId, nextProfile)` (never open a second `DocumentService` document).
- **Zero Blocking on `require(ClientSettingsStore)`**: All `WaitForChild` calls for remotes inside `ClientSettingsStore.luau` MUST run inside `task.spawn` so client controllers requiring `ClientSettingsStore` boot instantaneously even if remotes are created a frame later.
- **Preserve Brand-New Account Locale**:
  - `DataConfig.default.settings = nil` (and `migrateV2ToV3` keeps `settings = nil` when absent).
  - When `profile.settings == nil`, `SettingsSessionDomain` derives `locale` from `player.LocaleId` (`"ko"` if `LocaleId` starts with `"ko"`, else `"en-us"`) and sends `customized = false`, so a new Korean player who has never opened Settings stays in Korean and is NOT forced into English.
  - Once the player patches ANY setting (even only `sfxVolume`), `SettingsSessionDomain.applyPatch` seeds from `effectiveSettings(profile, player.LocaleId)` before applying the patch, preserving their Korean/English locale while persisting `profile.settings` (`customized = true`).

## 4. Specification & Data Contracts

### 4.1 `src/ServerScriptService/Server/Core/DataConfig.luau`
```luau
export type ProfileSettings = {
	sfxVolume: number,
	bgmVolume: number,
	reducedVfx: boolean,
	showDamageText: boolean,
	cameraShake: boolean,
	locale: "en-us" | "ko",
}

export type PlayerProfile = {
	-- existing v2 fields unchanged...
	schemaVersion: number, -- 3
	-- ...
	settings: ProfileSettings?,
}
```
- `isOptionalSettings(value: any): boolean`:
  - Returns `true` if `value == nil`.
  - Otherwise requires `type(value) == "table"`, `isUnitInterval(value.sfxVolume)`, `isUnitInterval(value.bgmVolume)`, `type(value.reducedVfx) == "boolean"`, `type(value.showDamageText) == "boolean"`, `type(value.cameraShake) == "boolean"`, and `(value.locale == "en-us" or value.locale == "ko")`.
- `DataConfig.default`: `schemaVersion = 3`, `settings = nil`.
- `DataConfig.check`: requires `value.schemaVersion == 3` and `isOptionalSettings(value.settings)` alongside all existing v2 checks.
- `DataConfig.migrations`:
  - `[1]`: existing `migrateV1ToV2` (`backwardsCompatible = false`).
  - `[2]`: `migrateV2ToV3` (`backwardsCompatible = false`): returns a fresh cloned table preserving all v2 fields, sets `schemaVersion = 3`, and copies `settings` if `isOptionalSettings(data.settings)` and `type(data.settings) == "table"` (else `nil`). Never mutates input `data`.

### 4.2 `src/ServerScriptService/Server/Domain/SettingsSessionDomain.luau`
Use the established dual-require pattern (`if script then ... else loadModule(...)`) to require `SettingsRules`, `DataConfig`, and `IdleSessionDomain`.
```luau
export type SettingsSyncPayload = {
	settings: SettingsRules.SettingsState,
	customized: boolean,
	revision: number?,
}

local SettingsSessionDomain = {}

function SettingsSessionDomain.defaultLocaleForId(localeId: string?): SettingsRules.LocaleCode
function SettingsSessionDomain.effectiveSettings(
	profile: DataConfig.PlayerProfile,
	localeId: string?
): (SettingsRules.SettingsState, boolean)
function SettingsSessionDomain.buildSyncPayload(
	profile: DataConfig.PlayerProfile,
	localeId: string?,
	revision: number?
): SettingsSyncPayload
function SettingsSessionDomain.applyPatch(
	profile: DataConfig.PlayerProfile,
	patchPayload: unknown,
	localeId: string?
): (boolean, DataConfig.PlayerProfile, SettingsRules.SettingsState, string?)
function SettingsSessionDomain.resetDefaults(
	profile: DataConfig.PlayerProfile
): (DataConfig.PlayerProfile, SettingsRules.SettingsState)
```
Rules:
1. `defaultLocaleForId(localeId)`: if `type(localeId) == "string"` and `string.sub(string.lower(localeId), 1, 2) == "ko"`, return `"ko"`, else `"en-us"`.
2. `effectiveSettings(profile, localeId)`:
   - If `type(profile.settings) == "table"`, return `(SettingsRules.readSettings(profile.settings), true)`.
   - Otherwise start from `SettingsRules.defaultSettings()`, set `locale = defaultLocaleForId(localeId)`, and return `(state, false)`.
3. `applyPatch(profile, patchPayload, localeId)`:
   - Validate via `SettingsRules.validatePatch(patchPayload)`. If invalid, return `(false, profile, currentSettings, reason)` without mutating `profile`.
   - Clone `profile` via `IdleSessionDomain.cloneProfile(profile)`, compute `nextSettings = SettingsRules.applyPatch(currentSettings, validPatch)`, assign `nextProfile.settings = SettingsRules.copySettings(nextSettings)`, and return `(true, nextProfile, nextSettings, nil)`.
4. `resetDefaults(profile)`:
   - Clone `profile` via `IdleSessionDomain.cloneProfile(profile)`, compute `defaults = SettingsRules.defaultSettings()`, assign `nextProfile.settings = SettingsRules.copySettings(defaults)`, and return `(nextProfile, defaults)`.

### 4.3 `src/ServerScriptService/Server/Adapters/SettingsRuntimeAdapter.luau`
```luau
local SettingsRuntimeAdapter = {}

function SettingsRuntimeAdapter.init(): ()
function SettingsRuntimeAdapter.stop(): ()
```
- Creates/reuses `RemoteNames.SettingsAction` and `RemoteNames.SettingsStateSync` under `ReplicatedStorage[RemoteNames.Folder]`.
- Configures `RequestGate.new`:
  - `minIntervals = { RequestSync = 0.25, Patch = 0.08, Reset = 0.25 }`
  - `maxBurst = 8`, `burstWindowSec = 1.0`.
- On `IdleLoopAdapter.onSessionReady(player)`: fetches `profile = IdleLoopAdapter.getProfile(player.UserId)` and pushes `SettingsSessionDomain.buildSyncPayload(profile, player.LocaleId, nil)` to `SettingsStateSync:FireClient(player, payload)`.
- On `SettingsAction.OnServerEvent(player, action, payload, clientRevision)`:
  - Validates `type(action) == "string"`, checks `requestGate:allow(player.UserId, action, os.clock())`, validates optional finite non-negative integer `clientRevision`.
  - `"RequestSync"`: sends `buildSyncPayload(profile, player.LocaleId, clientRevision)`.
  - `"Patch"`: calls `SettingsSessionDomain.applyPatch(profile, payload, player.LocaleId)`; if `ok`, calls `IdleLoopAdapter.updateProfile(player.UserId, nextProfile)` and replies with `buildSyncPayload(nextProfile, player.LocaleId, clientRevision)`; if not `ok`, replies with current `buildSyncPayload(profile, player.LocaleId, clientRevision)` so the client stays in sync.
  - `"Reset"`: calls `SettingsSessionDomain.resetDefaults(profile)`, commits via `IdleLoopAdapter.updateProfile`, and replies with `buildSyncPayload(nextProfile, player.LocaleId, clientRevision)`.
- On `Players.PlayerRemoving`: calls `requestGate:clear(player.UserId)`.
- `stop()` disconnects all connections and `sessionReadyDisconnect`.

### 4.4 `src/StarterPlayer/StarterPlayerScripts/Client/Systems/ClientSettingsStore.luau`
Keep existing exported API unchanged (`get`, `patch`, `resetDefaults`, `onChanged`):
- Maintain `local localRevision = 0` and `local syncedRevision = 0`, plus `local actionRemote: RemoteEvent? = nil`.
- Inside `task.spawn(...)`: wait for `ReplicatedStorage[RemoteNames.Folder]` -> `SettingsAction` & `SettingsStateSync`, connect `SettingsStateSync.OnClientEvent`, and fire `actionRemote:FireServer("RequestSync")`.
- On `SettingsStateSync(payload)`:
  - Ignore non-table payloads or missing `payload.settings`.
  - If `type(payload.revision) == "number"`: ignore stale responses where `payload.revision < localRevision`, else update `syncedRevision = payload.revision`.
  - If `payload.revision == nil` (initial server push on join) and `localRevision > 0`: ignore so an early user click isn't clobbered by a late join sync.
  - Adopt `state = SettingsRules.readSettings(payload.settings)`.
  - If `payload.customized == true`: call `Localization.setLocale(state.locale)`.
  - Notify all `onChanged` listeners.
- Inside `patch(payload)`:
  - After applying locally and notifying listeners, increment `localRevision += 1`; if `actionRemote ~= nil`, call `actionRemote:FireServer("Patch", validPatch, localRevision)`.
- Inside `resetDefaults()`:
  - After resetting locally and notifying listeners, increment `localRevision += 1`; if `actionRemote ~= nil`, call `actionRemote:FireServer("Reset", nil, localRevision)`.

## 5. Edge Cases to Verify (`tests/unit/SettingsSessionDomain.spec.luau`)
- `DataConfig.default` has `schemaVersion == 3`, `settings == nil`, and passes `DataConfig.check`.
- Sequential `v1 -> v2 -> v3` migration (`migrations[1]` then `migrations[2]`) produces a valid v3 profile passing `DataConfig.check` without mutating the source v1/v2 table; re-running `migrations[2]` on a v3 profile with custom `settings` is idempotent.
- `DataConfig.check` rejects invalid `settings`: `sfxVolume = -0.1`, `bgmVolume = 1.5`, `sfxVolume = 0/0`, `reducedVfx = "yes"`, `locale = "jp"`, or `settings = "bad"`.
- `IdleSessionDomain.cloneProfile` deep-copies `settings` so mutating the clone's `settings` does NOT mutate the original profile.
- `SettingsSessionDomain.defaultLocaleForId`: `"ko-kr"`, `"KO"`, `"ko"` -> `"ko"`; `"en-us"`, `"ja-jp"`, `""`, `nil` -> `"en-us"`.
- `SettingsSessionDomain.effectiveSettings`: when `profile.settings == nil` and `localeId = "ko-kr"`, returns `locale = "ko"` and `customized = false`.
- `SettingsSessionDomain.applyPatch` on an uncustomized Korean profile with `{ sfxVolume = 0.6 }` persists `sfxVolume = 0.6` AND preserves `locale = "ko"` (`customized = true`), passing `DataConfig.check`.
- `SettingsSessionDomain.applyPatch` rejects invalid payloads (`{}`, unknown key, `NaN` volume, invalid locale) without mutating `profile`.
- `SettingsSessionDomain.resetDefaults` returns a valid v3 profile with `SettingsRules.defaultSettings()` stored in `profile.settings` and passes `DataConfig.check`.

## 6. Acceptance Criteria (Automated Tests Only)
- [x] `DataConfig.luau` upgrades cleanly to Schema v3 (`settings: ProfileSettings?`, `migrateV2ToV3`) and stays 100% pure Luau.
- [x] `IdleSessionDomain.cloneProfile` preserves and deep-copies `profile.settings`.
- [x] `SettingsSessionDomain.luau` is 100% pure Luau with `--!strict` (zero Roblox globals).
- [x] `SettingsRuntimeAdapter.luau` is wired in `ServerBootstrap.server.luau` using `IdleLoopAdapter` + `RequestGate` + `RemoteNames.SettingsAction` / `SettingsStateSync`.
- [x] `ClientSettingsStore.luau` hydrates persisted settings asynchronously (non-blocking `require`) and persists `patch` / `resetDefaults` with revision protection.
- [x] `tests/unit/SettingsSessionDomain.spec.luau` passes all v3 migration, validation, locale preservation, and patch/reset tests, and existing `AtlasLayoutRules.spec.luau` / `EquipmentSessionDomain.spec.luau` pass with Schema v3.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
