# TASK-020: M5-F3c Excel-Driven SoundDataSheet Loader & SoundManager Refactor

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Status**: DONE
- **Pillar**: Infra / HackAndSlash / BossAction (Milestone M5-F3c — Data-Driven Audio SSOT from `SoundDataSheet.xlsx`)

## 1. Goal (1-2 sentences)
Refactor WildHunter's client audio system so `src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx` (already seeded & serialized to `SoundDataSheet.txt`) is the **Single Source of Truth** for all BGM and SFX playback settings (`AssetId`, `Volume`, `PlaybackSpeedMin/Max`, `Looped`, `Cooldown`, `MaxConcurrent`, `Priority`, `SpatialMode`, `RollOffMin/MaxDistance`, `FadeIn`, `FadeOut`, `MaxDuration`, `Enabled`), allowing the designer to tune or swap any game audio directly in Excel without touching Luau code.

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Config/SoundTableLoader.luau`
  - 100% pure Luau `--!strict` parser/validator for `SoundDataSheet` rows (matches `CombatTableLoader` / `DungeonTableLoader` conventions).
- `tests/unit/SoundTableLoader.spec.luau`
  - Lune unit tests covering valid parsing, `AssetId` normalization & scientific-notation guard, all schema validation errors, `resolve` / `Enabled = 0`, deterministic `pickPlaybackSpeed`, `resolveEffectiveVolume`, and live validation of `src/ReplicatedStorage/Shared/Table/SoundDataSheet.txt`.

### Modify
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/SoundManager.luau`
  - Refactor to load sound definitions from `TableData.rows("SoundDataSheet")` via `SoundTableLoader.build(...)` (removing hardcoded `DEFAULT_ASSETS`, `ReplicatedStorage.AudioAssets` lookup, and hardcoded `CombatFeelRules.getSfxPolicy` coupling).
  - Support `SoundGroup` routing (`BGM` -> `settings.bgmVolume`; `UI`/`Combat`/`System` -> `settings.sfxVolume`), per-row `MaxConcurrent` / `Cooldown` / `Priority`, random pitch (`PlaybackSpeedMin..Max`), `Global2D` & `World3D` (`RollOffMinDistance` / `RollOffMaxDistance`), `FadeIn` / `FadeOut`, `MaxDuration` auto-cutoff, `Common` row fallback via `SoundVoiceBudget.pickPlayable`, and 2-slot crossfading `playBgm` / `stopBgm`.
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
  - Pass `{ volumeMult = if isLocalAttacker then 1.0 else 0.55, position = position }` to `SoundManager.playCue(...)` on combat hits so `World3D` hit cues play spatially at the hit position, and call `SoundManager.playCue("PlayerDamaged")` when `isLocalDefender` takes a non-evaded hit.
- `src/StarterPlayer/StarterPlayerScripts/Client/SettingsController.client.luau`
  - Play `SoundManager.playCue("UiOpen")` when opening the Settings modal and `SoundManager.playCue("UiClose")` when closing it (keep existing `UiClick` on setting controls).

### Out of Scope (Do NOT touch)
- `src/ReplicatedStorage/Shared/Table/SoundDataSheet.xlsx` & `SoundDataSheet.txt` (already authored and synced by Antigravity).
- `scripts/sync_tables.py` & `scripts/sync_localization.py` (`SoundKey` exclusion is already in place).
- `src/ReplicatedStorage/Shared/Rules/CombatFeelRules.luau` & `tests/unit/CombatFeelRules.spec.luau` (keep existing hitstop/shake/policy rules and tests green and untouched).
- `SoundVoiceBudget.luau`, `SettingsRules.luau`, `ClientSettingsStore.luau`, `WildHunter.csv`, server adapters, or other HUD controllers (`IdleHudController`, `DungeonHudController`, `EquipmentHudController`, `PenRosterController`).

## 3. Reference (KDS Reuse — Read Only Exact Paths)
- From `docs/kds-index.md`:
  - `D:\KDefenceSimulator\src\ReplicatedStorage\Shared\DataLoader.luau` (`loadSoundRows`, `parseSoundAssetId`) — numeric `AssetId` -> `rbxassetid://...` normalization, Excel scientific-notation guard, and strict row field validation.
  - `D:\KDefenceSimulator\src\ReplicatedStorage\Controllers\SoundManager.luau` — `SoundGroup` volume routing (`Master -> BGM / UI / Combat / System`), `Global2D` vs `World3D` emitter setup, `MaxDuration` + `FadeOut` voice retirement, and 2-slot `BGM` crossfade pattern. Strip all KDS-specific `UnitId`, `RaidSoundPolicy`, `Tower`, and `AreaData` coupling.

## 4. Architecture & Safety Constraints
- **Pure Logic Boundary**: `SoundTableLoader.luau` MUST be 100% pure Luau with `--!strict` (ZERO `game`, `workspace`, `SoundService`, `Instance`, `TweenService`, `Vector3`, `os.clock`, or `typeof`). Use standard `type(...)` and inject `rng: (() -> number)?` for pitch selection.
- **Backward Compatibility**: `SoundManager.playCue(soundKey, volumeMultOrOptions)` MUST continue accepting both a plain number (`playCue("HitCrit", 0.55)`), `nil` (`playCue("UiClick")`), and a `PlayOptions` table (`playCue("HitCrit", { volumeMult = 0.55, position = pos })`).
- **Whitebox Silent Safety**: When `SoundDataSheet` has an empty `AssetId` (`""`) or `Enabled == false` or unknown `soundKey`, `SoundManager.playCue` / `playBgm` MUST return `false` silently without spawning `Sound`/`Part` instances or emitting console warnings.
- **Clean Teardown**: `SoundManager.cleanup()` MUST disconnect settings watchers, cancel all active `Tween`s, stop & destroy active SFX `Sound`s + `World3D` emitter `Part`s, and stop & destroy BGM slot `Sound`s.

## 5. Specification & Data Contracts

### 5.1 `src/ReplicatedStorage/Shared/Config/SoundTableLoader.luau`
```luau
export type SoundCategory = "BGM" | "UI" | "Combat" | "System"
export type SoundSpatialMode = "Global2D" | "World3D"

export type SoundRow = {
	Id: number,
	SoundKey: string,
	Category: SoundCategory,
	SpatialMode: SoundSpatialMode,
	AssetId: string, -- "" (silent whitebox) or "rbxassetid://<digits>"
	Volume: number, -- 0..1
	PlaybackSpeedMin: number, -- > 0
	PlaybackSpeedMax: number, -- >= PlaybackSpeedMin
	Looped: boolean,
	Cooldown: number, -- >= 0
	MaxConcurrent: number, -- integer >= 1
	Priority: number, -- integer 0..100
	RollOffMinDistance: number, -- 0 for Global2D; > 0 for World3D
	RollOffMaxDistance: number, -- 0 for Global2D; > RollOffMinDistance for World3D
	FadeIn: number, -- >= 0
	FadeOut: number, -- >= 0
	MaxDuration: number, -- >= 0 for BGM; > 0 for UI/Combat/System
	Enabled: boolean,
}

export type LoadedSoundCatalog = {
	rowsById: { [number]: SoundRow },
	rowsByKey: { [string]: SoundRow },
	orderedRows: { SoundRow }, -- sorted by Id ascending
	commonRow: SoundRow?, -- rowsByKey["Common"] if present and Enabled
}

function SoundTableLoader.parseAssetId(raw: string?): (boolean, string, string?)
function SoundTableLoader.build(rows: { { [string]: string } }): LoadedSoundCatalog
function SoundTableLoader.resolve(catalog: LoadedSoundCatalog, soundKey: string): SoundRow?
function SoundTableLoader.pickPlaybackSpeed(row: SoundRow, rng: (() -> number)?): number
function SoundTableLoader.resolveEffectiveVolume(
	row: SoundRow,
	categoryVolume: number,
	volumeMult: number?
): number
```

#### Validation & Parsing Rules
1. **`parseAssetId(raw)`**:
   - Trims whitespace. `nil`, `""`, or `"0"` -> `(true, "", nil)`.
   - Rejects Excel scientific notation matching `^[%+%-]?%d+%.?%d*[eE][%+%-]?%d+$` -> `(false, "", "scientific_notation")`.
   - Strips optional case-insensitive `"rbxassetid://"` prefix (e.g. `"rbxassetid://87929763070236"` -> `"87929763070236"`).
   - If remaining string matches `"^%d+$"` (and is not `"0"`) -> `(true, "rbxassetid://" .. digits, nil)`.
   - Otherwise -> `(false, "", "invalid_asset_id")`.
2. **`build(rows)`** (throws descriptive `error(...)` on invalid schema so bad Excel edits fail fast in Lune tests):
   - `Id`: positive integer (`>= 1`, `math.floor(id) == id`), unique across rows.
   - `SoundKey`: non-empty trimmed string, unique across rows.
   - `Category`: must be `"BGM"`, `"UI"`, `"Combat"`, or `"System"`.
   - `SpatialMode`: must be `"Global2D"` or `"World3D"`.
   - `AssetId`: validated via `parseAssetId(row.AssetId)`; error if invalid (including scientific notation).
   - `Volume`: finite number in `[0, 1]`.
   - `PlaybackSpeedMin`, `PlaybackSpeedMax`: finite numbers with `0 < PlaybackSpeedMin <= PlaybackSpeedMax`.
   - `Looped`, `Enabled`: accept `"0"` / `"1"` / `"false"` / `"true"` (case-insensitive, trimmed); error otherwise.
   - `Cooldown`: finite number `>= 0`.
   - `MaxConcurrent`: positive integer `>= 1`.
   - `Priority`: integer in `[0, 100]`.
   - `RollOffMinDistance`, `RollOffMaxDistance`:
     - When `SpatialMode == "Global2D"`: both MUST be `0`.
     - When `SpatialMode == "World3D"`: both finite with `0 < RollOffMinDistance < RollOffMaxDistance`.
   - `FadeIn`, `FadeOut`: finite numbers `>= 0`.
   - `MaxDuration`: finite number; `>= 0` when `Category == "BGM"`, strictly `> 0` when `Category ~= "BGM"`.
   - Ignore `Notes` column (optional designer memo).
   - Populate `orderedRows` sorted by `Id` ascending, and `commonRow = SoundTableLoader.resolve(catalog, "Common")`.
3. **`resolve(catalog, soundKey)`**:
   - Returns `row` only if `rowsByKey[soundKey]` exists AND `row.Enabled == true`; otherwise `nil`.
4. **`pickPlaybackSpeed(row, rng)`**:
   - If `row.PlaybackSpeedMin >= row.PlaybackSpeedMax`, return `row.PlaybackSpeedMin`.
   - Call `local sample = if rng ~= nil then rng() else 0.5`; clamp finite `sample` to `[0, 1]` (non-finite -> `0.5`); return `row.PlaybackSpeedMin + sample * (row.PlaybackSpeedMax - row.PlaybackSpeedMin)`.
5. **`resolveEffectiveVolume(row, categoryVolume, volumeMult)`**:
   - If `categoryVolume` is non-finite or `<= 0` or `row.Volume <= 0`, return `0`.
   - Clamp `cat = math.clamp(categoryVolume, 0, 1)`, `mult = if volumeMult == nil then 1 elseif isFinite(volumeMult) then math.clamp(volumeMult, 0, 2) else 1`.
   - Return `row.Volume * cat * mult`.

### 5.2 `src/StarterPlayer/StarterPlayerScripts/Client/Systems/SoundManager.luau`
```luau
export type PlayOptions = {
	volumeMult: number?,
	position: Vector3?,
	playbackSpeed: number?,
}

local SoundManager = {}

function SoundManager.playCue(soundKey: string, volumeMultOrOptions: (number | PlayOptions)?): boolean
function SoundManager.playBgm(soundKey: string): boolean
function SoundManager.stopBgm(fadeOutSec: number?): ()
function SoundManager.reload(): ()
function SoundManager.cleanup(): ()
```

#### Runtime Behavior
1. **Catalog Loading**:
   - Lazily load & cache `catalog = SoundTableLoader.build(TableData.rows("SoundDataSheet"))`.
   - `SoundManager.reload()` clears `TableData.clearCache("SoundDataSheet")` and rebuilds `catalog`.
2. **SoundGroups (`SoundService.WildHunterAudio`)**:
   - Create/reuse `Master` (`Volume = 1`) with children `BGM`, `UI`, `Combat`, `System`.
   - On init and inside `ClientSettingsStore.onChanged`:
     - `groups.BGM.Volume = settings.bgmVolume`
     - `groups.UI.Volume = settings.sfxVolume`
     - `groups.Combat.Volume = settings.sfxVolume`
     - `groups.System.Volume = settings.sfxVolume`
   - Because `SoundGroup` handles user `sfxVolume` / `bgmVolume`, each `Sound`'s own `Volume` is simply `row.Volume * clampedMult` (still short-circuiting early and returning `false` when `categoryVolume <= 0` or `effectiveVolume <= 0` so zero-volume settings never consume voice budget!).
3. **`playCue(soundKey, volumeMultOrOptions)`**:
   - Resolve `row = SoundTableLoader.resolve(catalog, soundKey)`. Return `false` if `nil` or `row.Category == "BGM"`.
   - Parse `volumeMultOrOptions` (`number` -> `{ volumeMult = value }`, `table` -> `PlayOptions`, `nil` -> `{}`).
   - Compute `effectiveVol = SoundTableLoader.resolveEffectiveVolume(row, settings.sfxVolume, options.volumeMult)`. Return `false` if `effectiveVol <= 0`.
   - Check `SoundVoiceBudget.allowCooldown(lastPlayedAt[row.Id] or -math.huge, now, row.Cooldown)`. Return `false` if on cooldown.
   - Pick playable row via `SoundVoiceBudget.pickPlayable(row, catalog.commonRow, failedAssets)`. Return `false` if `nil` or `playable.AssetId == ""`.
   - Admit via `SoundVoiceBudget.admit(refs, request, CombatFeelRules.MAX_ACTIVE_VOICES, playable.MaxConcurrent, true)` (using per-row `playable.MaxConcurrent` and `playable.Priority`). If `"drop"` return `false`; if `"steal"` retire victim voice cleanly.
   - Configure `Sound`:
     - `SoundId = playable.AssetId`, `Looped = playable.Looped`, `SoundGroup = groups[playable.Category]`.
     - `PlaybackSpeed`: use finite positive `options.playbackSpeed` if provided, else `SoundTableLoader.pickPlaybackSpeed(playable, math.random)`.
     - **Spatial routing**:
       - If `playable.SpatialMode == "World3D"` and `options.position ~= nil`: create a small invisible non-colliding anchored emitter `Part` inside `Workspace.WildHunterClientSounds`, position at `options.position`, parent `Sound` to the emitter, set `RollOffMode = Enum.RollOffMode.InverseTapered`, `RollOffMinDistance = playable.RollOffMinDistance`, `RollOffMaxDistance = playable.RollOffMaxDistance`.
       - Otherwise (`Global2D`, or `World3D` called without a `position`): parent `Sound` to `SoundService.WildHunterSfx`.
     - **FadeIn**: if `playable.FadeIn > 0`, start `sound.Volume = 0` and Tween to `targetVolume = playable.Volume * clampedMult`; else set `sound.Volume = targetVolume`.
     - **MaxDuration + FadeOut**: if `playable.MaxDuration > 0`, schedule `task.delay` guarded by `SoundVoiceBudget.isCurrentGeneration` to fade out over `math.min(playable.FadeOut, playable.MaxDuration)` before retiring and destroying the `Sound` (+ 3D emitter `Part` if any).
4. **`playBgm(soundKey)` / `stopBgm(fadeOutSec)`**:
   - Maintain a 2-slot BGM crossfade state under `SoundService.WildHunterBgm` routed to `groups.BGM`.
   - `playBgm(soundKey)`: resolves `row = SoundTableLoader.resolve(catalog, soundKey)`; requires `row ~= nil and row.Category == "BGM" and row.AssetId ~= ""` and not in `failedAssets`. If the same `row.Id` is already playing, return `true`. Otherwise fade out the previous active BGM slot over its `FadeOut`, configure the alternate slot (`SoundId`, `Looped = row.Looped`, `PlaybackSpeed = pickPlaybackSpeed(row, math.random)`), start playing, and fade in over `row.FadeIn` to `row.Volume`.
   - `stopBgm(fadeOutSec)`: increments BGM transition token and fades out active BGM slot(s) over `fadeOutSec or slot.fadeOut`, stopping on completion.

### 5.3 `CombatController.client.luau` & `SettingsController.client.luau`
- In `CombatController.client.luau` (`onHitBroadcast`):
  - Replace `SoundManager.playCue(cue, if isLocalAttacker then 1.0 else 0.55)` with:
    `SoundManager.playCue(cue, { volumeMult = if isLocalAttacker then 1.0 else 0.55, position = position })`
  - Inside `if isLocalDefender then`, in addition to `triggerShake("PlayerDamaged")`, call `SoundManager.playCue("PlayerDamaged")`.
- In `SettingsController.client.luau`:
  - Play `SoundManager.playCue("UiOpen")` when opening the settings modal and `SoundManager.playCue("UiClose")` when closing it.

## 6. Edge Cases to Verify
- `SoundTableLoader.spec.luau` loads the real `src/ReplicatedStorage/Shared/Table/SoundDataSheet.txt` via `CsvParser.parseRows` and verifies:
  - All seeded rows parse cleanly with zero errors.
  - Required keys exist: `BgmLobby`, `BgmDungeon`, `BgmBoss`, `HitLight`, `HitHeavy`, `HitCrit`, `Dodge`, `Evade`, `BossTelegraph`, `BossPartBreak`, `BossStun`, `BossKnockdown`, `PlayerDamaged`, `CageOpen`, `UiClick`, `UiOpen`, `UiClose`, `UiError`, `Reward`, `Upgrade`, `Common`.
- `SoundTableLoader.parseAssetId` normalizes `"87929763070236"` -> `"rbxassetid://87929763070236"`, `"rbxassetid://87929763070236"` -> `"rbxassetid://87929763070236"`, `""` / `"0"` -> `""`, and rejects `"1.18776e+14"` (`"scientific_notation"`) and `"abc"` (`"invalid_asset_id"`).
- `SoundTableLoader.build` rejects duplicate `Id`, duplicate `SoundKey`, invalid `Category` / `SpatialMode`, out-of-range `Volume` / `Priority`, `PlaybackSpeedMin > PlaybackSpeedMax`, non-zero `RollOff` on `Global2D`, `RollOffMin >= RollOffMax` on `World3D`, and `MaxDuration <= 0` on SFX.
- `SoundTableLoader.resolve` returns `nil` when `Enabled == false` or `soundKey` does not exist.
- `SoundTableLoader.pickPlaybackSpeed` stays deterministic with injected `rng` and handles `NaN`/`Inf` RNG outputs safely.
- `SoundTableLoader.resolveEffectiveVolume` returns `0` on `categoryVolume <= 0` or `NaN`/`Inf` and clamps `volumeMult` to `[0, 2]`.

## 7. Acceptance Criteria (Automated Tests Only)
- [x] `src/ReplicatedStorage/Shared/Config/SoundTableLoader.luau` is 100% pure Luau with `--!strict` (zero Roblox globals).
- [x] `tests/unit/SoundTableLoader.spec.luau` passes all unit tests AND validates live `src/ReplicatedStorage/Shared/Table/SoundDataSheet.txt`.
- [x] `SoundManager.luau` loads all audio cues exclusively from `SoundDataSheet` via `TableData` + `SoundTableLoader` (no hardcoded `DEFAULT_ASSETS` / `AudioAssets`), routes `BGM` vs `SFX` `SoundGroup`s, supports 2D/3D spatial playback, pitch randomization, per-row `MaxConcurrent`/`Cooldown`/`Priority`, `FadeIn`/`FadeOut`/`MaxDuration`, `playBgm`/`stopBgm`, and silent whitebox safety.
- [x] `CombatController.client.luau` passes hit `position` to `SoundManager.playCue` and triggers `"PlayerDamaged"` for local defender hits; `SettingsController.client.luau` triggers `"UiOpen"` / `"UiClose"`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
