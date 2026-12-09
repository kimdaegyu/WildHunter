# TASK-018: M5-F3a Pure Audio Voice Budget, Settings Rules, Combat Feel Rules & Field Farming Sim

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Status**: DONE
- **Pillar**: HackAndSlash / BossAction / Infra (Milestone M5-F3a — Pure Audio Voice Budget, Client Settings/Reduced-VFX/Locale Rules, Hitstop/Camera-Shake/SFX Policy, & Field Farming Balance Simulation)

## 1. Goal (1-2 sentences)
Establish the 100% pure-Luau foundation for WildHunter's M5 combat feel, mobile VFX scaling, and audio voice budgeting (`SoundVoiceBudget`, `SettingsRules`, `CombatFeelRules`), and add the deterministic `tests/sim/FieldFarming.spec.luau` simulation validating Diablo-style hack-and-slash TTK, multi-target AoE clears, Capture Cage/EXP drops, and party HP scaling on live Excel tables.

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Util/SoundVoiceBudget.luau`
  - Pure voice-budget admission (`play` / `steal` / `drop`), per-row voice caps (with optional `priorityRowCap`), cooldown gate, generation guard, and failed-asset fallback (`pickPlayable`).
- `src/ReplicatedStorage/Shared/Rules/SettingsRules.luau`
  - Pure client preferences model (`sfxVolume`, `bgmVolume`, `reducedVfx`, `showDamageText`, `cameraShake`, `locale: "en-us" | "ko"`), immutable patch validation/application, volume normalization, and Reduced-VFX / shake scaling helpers.
- `src/ReplicatedStorage/Shared/Rules/CombatFeelRules.luau`
  - Pure deterministic combat-juice specification: hitstop durations, camera shake impulse/decay curves by combat event (`NormalHit`, `CritHit`, `BossPartBreak`, `BossStun`, `BossKnockdown`, `PlayerDamaged`, `PvpEvade`), and SFX cue policy (`rowId`, `priority`, `cooldownSec`, `volumeScale`) feeding `SoundVoiceBudget`.
- `tests/unit/SoundVoiceBudget.spec.luau`
- `tests/unit/SettingsRules.spec.luau`
- `tests/unit/CombatFeelRules.spec.luau`
- `tests/sim/FieldFarming.spec.luau`

### Out of Scope (Do NOT touch)
- Client controllers (`CombatController`, `IdleHudController`, `DungeonHudController`, `EquipmentHudController`, `PenRosterController`, `FieldMobController`) — runtime SoundManager, Settings Modal, and Combat Feel adapter wiring are deferred to `TASK-019`.
- Server adapters, `DataConfig.luau`, `RemoteNames.luau`, `WildHunter.csv`, or `.xlsx` data sheets.

## 3. Reference (KDS Reuse)
- From `docs/kds-index.md`:
  - `D:\KDefenceSimulator\src\ReplicatedStorage\Shared\Util\SoundVoiceBudget.luau` — port the pure voice admission, per-row cap, cooldown, generation check, and `pickPlayable` fallback verbatim (with `--!strict` and NaN/Inf/zero-bound safety hardening).
  - `D:\KDefenceSimulator\src\ReplicatedStorage\Shared\SettingsRules.luau` — adapt the volume normalization (`0..1` in `0.01` steps), strict patch validation, and `DECORATIVE_FACTOR = 0.5` Reduced-VFX scaling; strip all KDS tower-defense panel layout constants and `PlayerDataSchema` coupling.

## 4. Architecture & Pure-Logic Constraints
- Every created source file MUST begin with `--!strict` and pass `stylua` + `selene` with zero warnings.
- **Zero Roblox Engine Globals**: NO `game`, `workspace`, `RunService`, `Players`, `SoundService`, `Instance`, `Vector3`, `os.clock`, or `typeof` (use standard Luau `type(...)`) inside `Shared/Util/SoundVoiceBudget.luau`, `Shared/Rules/SettingsRules.luau`, and `Shared/Rules/CombatFeelRules.luau`.
- **Strict Immutability & Finite Input Guards**: Never mutate caller-supplied tables; reject or safely sanitize `NaN`, `±math.huge`, negative durations, and unknown keys.

## 5. Specification & Data Contracts

### 5.1 `src/ReplicatedStorage/Shared/Util/SoundVoiceBudget.luau`
```luau
export type VoiceRef = {
	RowId: number,
	Priority: number,
	StartedAt: number,
}

export type PlayableRow = {
	Id: number,
	AssetId: string,
}

export type AdmitAction = "play" | "steal" | "drop"

export type AdmitResult = {
	Action: AdmitAction,
	VictimIndex: number?,
}

function SoundVoiceBudget.allowCooldown(lastPlayClock: number, now: number, cooldown: number): boolean
function SoundVoiceBudget.isCurrentGeneration(current: number, captured: number): boolean
function SoundVoiceBudget.pickPlayable<T>(preferred: T?, common: T?, failedAssets: { [string]: boolean }): T?
function SoundVoiceBudget.admit(
	active: { VoiceRef },
	request: VoiceRef,
	maxActive: number,
	maxPerRow: number,
	priorityRowCap: boolean?
): AdmitResult
```
Edge-case rules:
- `allowCooldown`: returns `true` when `cooldown <= 0`; returns `false` if `now` or `lastPlayClock` is non-finite (`NaN`/`±Inf`); otherwise `now - lastPlayClock >= cooldown`.
- `admit`: if `maxActive <= 0` or `maxPerRow <= 0` (or non-finite) -> return `{ Action = "drop" }`. Preserve KDS's deterministic victim selection: when at `maxPerRow`, steal oldest in row (or lowest-priority-then-oldest when `priorityRowCap == true`, dropping if all active row voices have strictly higher priority); when at `maxActive`, steal lowest-priority-then-oldest voice with `voice.Priority <= request.Priority`, or drop if none qualify.

### 5.2 `src/ReplicatedStorage/Shared/Rules/SettingsRules.luau`
```luau
export type LocaleCode = "en-us" | "ko"

export type SettingsState = {
	sfxVolume: number, -- 0.0 .. 1.0 (0.01 step)
	bgmVolume: number, -- 0.0 .. 1.0 (0.01 step)
	reducedVfx: boolean,
	showDamageText: boolean,
	cameraShake: boolean,
	locale: LocaleCode,
}

export type SettingsPatch = {
	sfxVolume: number?,
	bgmVolume: number?,
	reducedVfx: boolean?,
	showDamageText: boolean?,
	cameraShake: boolean?,
	locale: LocaleCode?,
}

SettingsRules.DECORATIVE_VFX_FACTOR = 0.5
SettingsRules.REDUCED_SHAKE_FACTOR = 0.4
SettingsRules.MAX_PATCH_KEYS = 6

function SettingsRules.defaultSettings(): SettingsState
function SettingsRules.copySettings(settings: SettingsState): SettingsState
function SettingsRules.normalizeVolume(value: number): number
function SettingsRules.volumeToPercent(volume: number): number
function SettingsRules.percentToVolume(percent: number): number
function SettingsRules.isValidLocale(value: unknown): boolean
function SettingsRules.readSettings(raw: unknown): SettingsState
function SettingsRules.validatePatch(payload: unknown): (boolean, SettingsPatch?, string?)
function SettingsRules.applyPatch(current: SettingsState, patch: SettingsPatch): SettingsState
function SettingsRules.effectiveVfxCount(count: number, reducedVfx: boolean): number
function SettingsRules.effectiveVfxRate(rate: number, reducedVfx: boolean): number
function SettingsRules.effectiveShakeIntensity(baseIntensity: number, cameraShake: boolean, reducedVfx: boolean): number
```
Rules:
- `defaultSettings()`: `{ sfxVolume = 0.8, bgmVolume = 0.5, reducedVfx = false, showDamageText = true, cameraShake = true, locale = "en-us" }`.
- `normalizeVolume(value)`: returns `0` if non-finite, else clamps to `[0, 1]` and rounds to nearest `0.01` (`math.floor(clamped * 100 + 0.5) / 100`).
- `validatePatch(payload)`:
  - Rejects non-table (`"type"`), empty table (`"empty"`), `> MAX_PATCH_KEYS` (`"size"`), non-string or unknown key (`"key"`).
  - `sfxVolume` / `bgmVolume`: must be finite number (else `"volume"`), normalized via `normalizeVolume`.
  - `reducedVfx` / `showDamageText` / `cameraShake`: must be boolean (else `"boolean"`).
  - `locale`: must be `"en-us"` or `"ko"` (else `"locale"`).
- `applyPatch(current, patch)`: returns a fresh `SettingsState` copy without mutating `current` or `patch`.
- `effectiveVfxCount(count, reducedVfx)`: returns `0` if non-finite or `<= 0`; if `reducedVfx` returns `math.floor(count * 0.5)`; else `math.floor(count)`.
- `effectiveVfxRate(rate, reducedVfx)`: returns `0` if non-finite or `<= 0`; if `reducedVfx` returns `rate * 0.5`; else `rate`.
- `effectiveShakeIntensity(baseIntensity, cameraShake, reducedVfx)`: returns `0` if `not cameraShake` or non-finite or `<= 0`; if `reducedVfx` returns `baseIntensity * 0.4`; else `baseIntensity`.

### 5.3 `src/ReplicatedStorage/Shared/Rules/CombatFeelRules.luau`
```luau
export type FeedbackEvent =
	"NormalHit"
	| "CritHit"
	| "BossPartBreak"
	| "BossStun"
	| "BossKnockdown"
	| "PlayerDamaged"
	| "PvpEvade"

export type SfxCueId =
	"HitLight"
	| "HitHeavy"
	| "HitCrit"
	| "Dodge"
	| "Evade"
	| "BossTelegraph"
	| "BossPartBreak"
	| "BossStun"
	| "CageOpen"
	| "UiClick"

export type HitstopSpec = {
	durationSec: number, -- 0 .. 0.085 (never sluggish)
	timeScale: number, -- 0.05 .. 1.0 (e.g. animation speed factor during micro-freeze)
}

export type ShakeImpulse = {
	amplitudeStuds: number,
	durationSec: number,
	frequencyHz: number,
}

export type SfxCuePolicy = {
	cueId: SfxCueId,
	rowId: number, -- Unique positive integer for SoundVoiceBudget
	priority: number, -- Higher = harder to steal (1..100)
	cooldownSec: number,
	volumeScale: number, -- 0.0 .. 1.0
}

export type ActiveShake = {
	amplitudeStuds: number,
	durationSec: number,
	frequencyHz: number,
	elapsedSec: number,
}

CombatFeelRules.MAX_ACTIVE_VOICES = 14
CombatFeelRules.MAX_PER_ROW_VOICES = 3
CombatFeelRules.MAX_HITSTOP_SEC = 0.085
CombatFeelRules.MAX_SHAKE_AMPLITUDE = 1.25

function CombatFeelRules.getHitstop(event: FeedbackEvent, reducedVfx: boolean?): HitstopSpec
function CombatFeelRules.getShakeImpulse(event: FeedbackEvent, cameraShake: boolean?, reducedVfx: boolean?): ShakeImpulse
function CombatFeelRules.getSfxPolicy(cueId: SfxCueId): SfxCuePolicy?
function CombatFeelRules.mergeShake(current: ActiveShake?, impulse: ShakeImpulse): ActiveShake?
function CombatFeelRules.stepShake(current: ActiveShake?, dt: number): (ActiveShake?, number)
```
Deterministic behavior:
- **Hitstop**:
  - `NormalHit`: `0.02s` (`timeScale = 0.25`); `CritHit`: `0.045s` (`0.15`); `BossPartBreak`: `0.075s` (`0.08`); `BossStun`: `0.065s` (`0.10`); `BossKnockdown`: `0.06s` (`0.12`); `PlayerDamaged` / `PvpEvade`: `0` (`timeScale = 1.0`).
  - When `reducedVfx == true`: scale `durationSec` by `0.5` (and clamp to `[0, MAX_HITSTOP_SEC]`).
- **Camera Shake**:
  - Base amplitudes (studs): `NormalHit = 0.14` (`0.10s`, `26Hz`), `CritHit = 0.34` (`0.16s`, `28Hz`), `BossPartBreak = 0.72` (`0.28s`, `22Hz`), `BossStun = 0.56` (`0.24s`, `22Hz`), `BossKnockdown = 0.62` (`0.26s`, `20Hz`), `PlayerDamaged = 0.42` (`0.18s`, `24Hz`), `PvpEvade = 0.10` (`0.08s`, `30Hz`).
  - If `cameraShake == false`, return zeroed `{ amplitudeStuds = 0, durationSec = 0, frequencyHz = 0 }`.
  - If `reducedVfx == true`, scale `amplitudeStuds` by `0.4`.
- **`mergeShake(current, impulse)`**:
  - If `impulse.amplitudeStuds <= 0 or impulse.durationSec <= 0` (or non-finite), return clone of `current` (or `nil`).
  - Otherwise compute remaining strength of `current` (`current.amplitudeStuds * math.max(0, 1 - current.elapsedSec / current.durationSec)`) and return a new `ActiveShake` taking `amplitudeStuds = math.min(MAX_SHAKE_AMPLITUDE, math.max(remaining, impulse.amplitudeStuds))`, `durationSec = math.max(remainingDuration, impulse.durationSec)`, `frequencyHz = impulse.frequencyHz`, `elapsedSec = 0`.
- **`stepShake(current, dt)`**:
  - Advances `elapsedSec` by non-negative finite `dt`.
  - If `current == nil` or `nextElapsed >= current.durationSec`, returns `(nil, 0)`.
  - Computes damped scalar displacement `offset = current.amplitudeStuds * ((1 - progress) ^ 2) * math.sin(nextElapsed * current.frequencyHz * 2 * math.pi)` where `progress = nextElapsed / current.durationSec`, returning `(nextShake, offset)`.
- **`getSfxPolicy(cueId)`**:
  - Returns a fresh copy of the cue's `SfxCuePolicy` (distinct `rowId` `1..10`, sensible `priority` where `BossPartBreak`/`BossStun`/`BossTelegraph` > `HitCrit`/`Evade` > `HitHeavy`/`CageOpen` > `HitLight`/`Dodge`/`UiClick`, and AoE-safe `cooldownSec >= 0.04` on hit cues so 15-mob cleaves never clip audio). Returns `nil` for unknown cue strings.

### 5.4 `tests/sim/FieldFarming.spec.luau` (Hack-and-Slash Balance Simulation)
Loads live serialized tables from `src/ReplicatedStorage/Shared/Table/` (`ConstDataSheet.txt`, `DungeonDataSheet.txt`, `MonsterDataSheet.txt`, `WeaponDataSheet.txt`, `WeaponMoveDataSheet.txt`, `BossPartDataSheet.txt`, `BossPatternDataSheet.txt`) via `CsvParser`, `DungeonTableLoader`, `CombatTableLoader`, `DamageRules`, `DungeonSessionRules`, and `FieldMobDomain`:
1. **Snappy Hack-and-Slash TTK Band (B1F Solo)**:
   - Compute starter Greatsword & DualBlades normal/heavy damage via `DamageRules` + real `WeaponDataSheet`/`WeaponMoveDataSheet`.
   - Assert B1F field mobs (`Moss Slime`, `Fang Boar`) die within snappy Diablo-style hit counts (e.g., `1..6` hits with starter weapon — never spongy `> 10` hits, never `0` damage).
2. **Multi-Target AoE Cleave & Drop Accrual**:
   - Spawn B1F `FieldMobDomain.createFloorSwarm(...)`, step mobs toward a hunter standing in the field zone, and execute repeated `FieldMobDomain.applyPlayerCleave(...)` cycles until `>= 20` kills occur (including respawns via `FieldMobDomain.stepSwarm`).
   - Assert deterministic Hunter EXP gain (`> 0`), material drops (`> 0`), Capture Cage drop roll works (`droppedEggIds` non-empty under low-roll RNG), and swarm remains immutable.
3. **Dynamic Party HP Scaling (1P → 4P + 10s Grace Delay)**:
   - Verify `DungeonSessionRules` + `FieldMobDomain.syncPartyHpMultiplier` scales mob HP up immediately when party grows `1 -> 4` (preserving HP ratio on wounded mobs) and holds the higher multiplier during the 10-second grace window before scaling back down once expired.

## 6. Acceptance Criteria (Automated Tests Only)
- [x] `SoundVoiceBudget.luau`, `SettingsRules.luau`, and `CombatFeelRules.luau` are 100% pure Luau with `--!strict` (zero Roblox globals).
- [x] `tests/unit/SoundVoiceBudget.spec.luau` covers `allowCooldown`, `isCurrentGeneration`, `pickPlayable` fallback/dedup/failure cache, and `admit` (`play`, row steal, `priorityRowCap` drop/steal, global priority steal/drop, invalid caps).
- [x] `tests/unit/SettingsRules.spec.luau` covers defaults, volume clamping/rounding, valid & invalid patches (`type`, `empty`, `size`, `key`, `volume`, `boolean`, `locale`, `NaN`/`Inf`), immutability, and Reduced-VFX / shake scaling.
- [x] `tests/unit/CombatFeelRules.spec.luau` covers all `FeedbackEvent` hitstop/shake profiles, `cameraShake = false`, `reducedVfx = true`, `mergeShake` peak retention + amplitude cap, `stepShake` decay to `nil`, and `getSfxPolicy` unique `rowId`s + AoE cooldowns.
- [x] `tests/sim/FieldFarming.spec.luau` passes all 3 hack-and-slash farming balance simulations against live Excel `.txt` tables.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
