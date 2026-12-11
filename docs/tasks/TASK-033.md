# TASK-033: Animation Keyframe Marker Binding & Shared Animation Driver

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(pure animation/marker contract rules, reusable whitebox-safe AnimationDriver, and clean marker/clip hookups across Combat, Boss, FieldMob, and PenWorld)*
- **Status**: DONE
- **Pillar**: BossAction / HackAndSlash / Idle / Infra (Phase 4-B of `docs/ROADMAP_V1.md`)

## 1. Goal (1-2 sentences)
Introduce a pure-Luau `AnimationContractRules` contract + shared `ReplicatedStorage.Core.AnimationDriver` (`ReplicatedStorage/Animations/` drop point with safe whitebox fallback) and wire all `docs/ASSET_SPEC.md` Keyframe Markers and Zone 1 animation clips across Player (Combat, CC, CarryCage, Dummy Auto-Train, Hitstop freeze), Boss (`Boss_AshWyvern` pattern/stun/knockdown/death), Field Mobs, and Pen Roaming Companions.

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Rules/AnimationContractRules.luau`
  - 100% pure Luau (`--!strict`, ZERO Roblox globals): defines the 14 standard Keyframe Marker names (`docs/ASSET_SPEC.md` §2), `parseMarkerEvent(markerName, param)`, Zone 1 clip manifest (`defaultZone1Clips()`), deterministic clip resolvers (`resolveCarryClip`, `resolveDummyAutoClip`, `resolveMobClip`, `resolveBossClip`), `shouldUseWhiteboxTilt(hasActiveAnimTrack)`, and `validateClipRegistry(registeredClipIds, requiredClips)`.
- `src/ReplicatedStorage/Core/AnimationDriver.luau`
  - Shared thin Roblox adapter usable on both Server and Client:
    - Resolves `Animation` instances under `ReplicatedStorage/Animations` (ignoring empty or `"rbxassetid://0"` IDs) or direct positive `rbxassetid://` / numeric strings.
    - `ensureFolder()` (server-safe helper to ensure `ReplicatedStorage/Animations` exists), `ensureAnimator(model)` (returns existing/created `Animator` under `Humanoid` or `AnimationController`, or `nil` for unrigged whitebox models).
    - `playClip(model, clipName, options)`: loads/plays track via `pcall`, prevents redundant restarts when the same clip is already playing (`restart ~= true`), subscribes requested Keyframe Markers via `GetMarkerReachedSignal` and forwards parsed `AnimationContractRules.MarkerEvent` to `onMarker`, and disconnects previous marker connections cleanly.
    - `stop(model, fadeTime?)`, `setSpeed(model, speed)`, `isPlaying(model)`, `getActiveClip(model)`, and `cleanup(model)` (also auto-cleans on `model.Destroying`).
- `tests/unit/AnimationContractRules.spec.luau`
  - Pure Lune unit tests verifying:
    - All `AnimClipName` rows in `WeaponMoveDataSheet.txt` and `BossPatternDataSheet.txt` and all `PrefabName` prefixes in `MonsterDataSheet.txt` align with `AnimationContractRules`.
    - All 14 standard Keyframe Markers parse cleanly (including `ChargeFlash` `"1".."3"`, `SFX` cue name, `Telegraph` `"Red"`/`"Unblockable"`, plus invalid/empty/`nil` inputs).
    - `resolveCarryClip`, `resolveDummyAutoClip`, `resolveMobClip`, `resolveBossClip`, `shouldUseWhiteboxTilt`, and `validateClipRegistry` edge cases.
    - Backward compatibility + 4th-argument `activePatternClip` behavior on `BossPoseRules.resolveBossPose`.

### Modify — Pure Rules & Server Adapters
- `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau`
  - Add an optional 4th argument `activePatternClip: string?` to `BossPoseRules.resolveBossPose(phase, isEnraged, bossPrefix, activePatternClip)`:
    - When `phase == "Telegraph" or phase == "Active" or phase == "Recovery"` and `activePatternClip` is a non-empty trimmed string, return `activePatternClip` as `animClipName` (otherwise keep existing `prefix .. "_Idle"` fallback so all existing 3-arg callers and tests pass with zero regression).
- `src/ServerScriptService/Server/ServerBootstrap.server.luau`
  - Call `AnimationDriver.ensureFolder()` right after `PrefabRegistry.init()` so `ReplicatedStorage/Animations` always exists for artists and clients.
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
  - In `presentBoss`:
    - Pass the active pattern's `animClipName` (when `boss.activePatternId ~= nil`) into `BossPoseRules.resolveBossPose`.
    - Drive `AnimationDriver.playClip(model, pose.animClipName, ...)` on the Boss model (looped for `Idle`/`Stun_Loop`/`Knockdown_Loop`, non-looped for attack patterns/`Death`), binding `Telegraph`, `HitStart`, `HitEnd`, `MoveStart`, `MoveEnd`, and `SFX` markers to update `BossLastMarker` / `BossMarkerParam` / `BossMarkerSeq` Attributes on the boss model.
    - Gate whitebox tilt (`pitchDeg` / `rollDeg` / `rootOffsetY`) with `AnimationContractRules.shouldUseWhiteboxTilt(AnimationDriver.isPlaying(model))` so rigged animated bosses are NEVER double-rotated, while whitebox bosses keep their exact existing pose tilt.
    - Call `AnimationDriver.cleanup(model)` when despawning/destroying boss models or on `BindToClose`.

### Modify — Client Controllers
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
  - Expand Keyframe Marker binding in `playClip` / `onMarker` to all `AnimationContractRules.STANDARD_MARKERS` parsed via `AnimationContractRules.parseMarkerEvent`:
    - Keep existing `HitStart`, `HitEnd`, `IFrameStart`, `IFrameEnd`, `ComboWindow`, `DodgeCancel`.
    - Wire `SuperArmorStart` / `SuperArmorEnd` (toggle super-armor visual + attribute), `ChargeFlash` (trigger `flashCharge` by stage 1/2/3), `MoveStart` / `MoveEnd` (set `CombatMoveActive` attribute), `Footstep` (soft movement cue), and `SFX` (play `SoundManager.playCue(event.soundCue)` when non-empty).
  - Freeze/resume `activeTrack:AdjustSpeed(0)` during Hitstop and restore `1` when Hitstop ends.
  - Wire **CarryCage** locomotion clips (`AnimationContractRules.resolveCarryClip(carrying, moving)` -> `Player_CarryCage_Idle` / `Player_CarryCage_Walk`) on a dedicated carry track that stops cleanly when carrying ends or character respawns.
  - Wire **Dummy Auto-Train** clip: when auto-training swings at the dummy, prefer `AnimationContractRules.resolveDummyAutoClip(weaponType)` (`Player_<Weapon>_DummyAuto`) and fall back to the weapon's `Normal1` clip if no `_DummyAuto` clip is authored.
- `src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau`
  - Fix rigged prefab anchoring in `adoptPrefab`: if the cloned prefab has a `Humanoid` or `AnimationController`, keep ONLY `PrimaryPart` (`HumanoidRootPart`) `Anchored = true` and leave rigged child parts `Anchored = false` (still `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `Massless = true`) so `Motor6D` joints animate freely! (Whitebox/unrigged models keep existing behavior.)
  - Drive `AnimationDriver.playClip(visual.model, AnimationContractRules.resolveMobClip(prefabName, state, moving), ...)` during mob motion updates and `AnimationDriver.cleanup(visual.model)` when hiding/destroying visuals.
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau`
  - Same rigged prefab anchoring fix on local companion visual clones (`PrimaryPart` anchored, rigged limb parts unanchored & massless when `Humanoid`/`AnimationController` exists).
  - Drive `AnimationDriver.playClip(visual, AnimationContractRules.resolveMobClip(prefabName, "Idle", moving), { looped = true })` so roaming Pen companions switch between `_Idle` and `_Walk` when real clips exist, and call `AnimationDriver.cleanup(visual)` in `untrackCompanion` and `Destroying`.

### Out of Scope (Do NOT touch)
- Excel sheets (`*.xlsx` / `*.txt`) and Localization CSVs (`WildHunter.csv`).
- Production VFX Prefabs (`ReplicatedStorage/Assets/VFX/`) and 2D Sprite Atlases (`TASK-034`).
- Production UI Modal overhauls (`TASK-035`–`TASK-037`).
- Authoring binary `.rbxm` animation files in git (artists upload clips via Roblox Studio into `ReplicatedStorage/Animations/`).

## 3. Reference (KDS Reuse)
- From `docs/kds-index.md`: `D:\KDefenceSimulator\src\ReplicatedStorage\Shared\Util\UnitAnimationUtil.luau` (concept reference only: `pcall`-guarded `LoadAnimation`, `Workspace` descent check before posing, clean track stop/destroy on model removal — do NOT copy KDS game enums, `UnitModelData`, or pistol-pose hacks).

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Rules/AnimationContractRules.luau`
```luau
--!strict
local AnimationContractRules = {}

export type MarkerKind =
	"Telegraph"
	| "HitStart"
	| "HitEnd"
	| "IFrameStart"
	| "IFrameEnd"
	| "ComboWindow"
	| "DodgeCancel"
	| "SuperArmorStart"
	| "SuperArmorEnd"
	| "ChargeFlash"
	| "MoveStart"
	| "MoveEnd"
	| "Footstep"
	| "SFX"

export type MarkerEvent = {
	kind: MarkerKind,
	param: string,
	stage: number?,
	soundCue: string?,
}

export type ClipAuditResult = {
	valid: boolean,
	missing: { string },
	invalidIds: { string },
}

AnimationContractRules.STANDARD_MARKERS = {
	"Telegraph",
	"HitStart",
	"HitEnd",
	"IFrameStart",
	"IFrameEnd",
	"ComboWindow",
	"DodgeCancel",
	"SuperArmorStart",
	"SuperArmorEnd",
	"ChargeFlash",
	"MoveStart",
	"MoveEnd",
	"Footstep",
	"SFX",
}

function AnimationContractRules.isStandardMarker(name: string): boolean
function AnimationContractRules.parseMarkerEvent(markerName: string, param: string?): MarkerEvent?
function AnimationContractRules.isValidAnimationId(assetId: string?): boolean
function AnimationContractRules.resolveCarryClip(isCarrying: boolean, isMoving: boolean): string?
function AnimationContractRules.resolveDummyAutoClip(weaponType: string): string
function AnimationContractRules.resolveMobClip(prefabName: string, state: string, isMoving: boolean): string
function AnimationContractRules.resolveBossClip(
	phase: string,
	activePatternClip: string?,
	isEnraged: boolean?,
	bossPrefix: string?
): string
function AnimationContractRules.shouldUseWhiteboxTilt(hasActiveAnimTrack: boolean): boolean
function AnimationContractRules.defaultZone1Clips(): { string }
function AnimationContractRules.validateClipRegistry(
	registeredClipIds: { [string]: string },
	requiredClips: { string }
): ClipAuditResult

return AnimationContractRules
```

### 4.2 Canonical Clip & Marker Rules
1. **`parseMarkerEvent(markerName, param)`**:
   - Returns `nil` if `markerName` is not one of the 14 `STANDARD_MARKERS`.
   - Trims `param` (empty string if `nil` or non-string).
   - For `"ChargeFlash"`: `stage = math.clamp(math.floor(tonumber(param) or 1), 1, 3)` (sanitizing `NaN`/`±Inf`).
   - For `"SFX"`: `soundCue = if trimmedParam ~= "" then trimmedParam else nil`.
   - For `"Footstep"`: `soundCue = if trimmedParam ~= "" then trimmedParam else "Footstep"`.
2. **`isValidAnimationId(assetId)`**:
   - Accepts `"rbxassetid://<positive integer>"` or a positive integer string (`> 0`). Rejects `""`, `"rbxassetid://0"`, negative numbers, `NaN`, or non-numeric garbage.
3. **`resolveCarryClip(isCarrying, isMoving)`**:
   - `false` -> `nil`.
   - `true, true` -> `"Player_CarryCage_Walk"`.
   - `true, false` -> `"Player_CarryCage_Idle"`.
4. **`resolveDummyAutoClip(weaponType)`**:
   - Known weapon (`"Greatsword" | "Hammer" | "DualBlades" | "Staff"`) -> `"Player_" .. weaponType .. "_DummyAuto"`, unknown fallback -> `"Player_Greatsword_DummyAuto"`.
5. **`resolveMobClip(prefabName, state, isMoving)`**:
   - Fallback prefix `"Mob_MossSlime"` if `prefabName` is empty/whitespace.
   - `"Dead"` or `"Death"` -> `prefix .. "_Death"`.
   - `"Attack"` or `"Attacking"` -> `prefix .. "_Attack_01"`.
   - `"Hit"` or `"Hitstun"` -> `prefix .. "_Hit"`.
   - `"Chase"` or `"Return"` or `"Walk"` or `isMoving == true` -> `prefix .. "_Walk"`.
   - Otherwise -> `prefix .. "_Idle"`.
6. **`resolveBossClip(phase, activePatternClip, isEnraged, bossPrefix)`**:
   - Fallback prefix `"Boss_AshWyvern"`.
   - `"Dead"` -> `prefix .. "_Death"`, `"KnockedDown"` -> `prefix .. "_Knockdown_Loop"`, `"Stunned"` -> `prefix .. "_Stun_Loop"`.
   - `"Telegraph"` / `"Active"` / `"Recovery"`: if `activePatternClip` is non-empty trimmed string, return it; else `prefix .. "_Idle"`.
   - Otherwise -> `prefix .. "_Idle"`.
7. **`shouldUseWhiteboxTilt(hasActiveAnimTrack)`**:
   - Returns `not (hasActiveAnimTrack == true)`.
8. **`defaultZone1Clips()`**:
   - Includes Player Common/CC/CarryCage (9), all 34 `WeaponMoveDataSheet` `AnimClipName`s + 4 `Player_<Weapon>_DummyAuto` (38), 3 Zone 1 Field Mobs × 5 clips (`_Idle`, `_Walk`, `_Attack_01`, `_Hit`, `_Death` = 15), and `Boss_AshWyvern` (`_Idle`, `_Walk`, `_ClawSwipe_01`, `_TailSweep_01`, `_LungingBite_01`, `_AshRoarSlam_01`, `_PartBreak`, `_Stun_Loop`, `_Knockdown_Loop`, `_Death` = 10) — total 72 unique clip names with zero duplicates.

### 4.3 `src/ReplicatedStorage/Core/AnimationDriver.luau`
```luau
--!strict
export type PlayOptions = {
	looped: boolean?,
	priority: Enum.AnimationPriority?,
	fadeTime: number?,
	speed: number?,
	restart: boolean?,
	markers: { string }?,
	onMarker: ((event: AnimationContractRules.MarkerEvent) -> ())?,
}

function AnimationDriver.ensureFolder(): Folder
function AnimationDriver.resolveAnimation(clipName: string): Animation?
function AnimationDriver.ensureAnimator(model: Model): Animator?
function AnimationDriver.playClip(model: Model, clipName: string, options: PlayOptions?): boolean
function AnimationDriver.setSpeed(model: Model, speed: number)
function AnimationDriver.stop(model: Model, fadeTime: number?)
function AnimationDriver.isPlaying(model: Model): boolean
function AnimationDriver.getActiveClip(model: Model): string?
function AnimationDriver.cleanup(model: Model)
```
- **Whitebox-Safe Rule**: If `ReplicatedStorage/Animations` is empty or does not contain `clipName`, or if `model` has no `Humanoid`/`AnimationController`, `playClip` cleanly returns `false` with **ZERO warnings** and leaves whitebox behavior untouched.

## 5. Edge Cases to Verify (in `tests/unit/AnimationContractRules.spec.luau`)
1. **Table Alignment**: Every `AnimClipName` in `WeaponMoveDataSheet.txt` (34 rows) and `BossPatternDataSheet.txt` (4 rows) is present in `AnimationContractRules.defaultZone1Clips()`, and every `PrefabName` in `MonsterDataSheet.txt` resolves valid `_Idle` / `_Walk` / `_Attack_01` / `_Death` clip names.
2. **No Duplicate Manifest Clips**: `defaultZone1Clips()` contains zero duplicate strings.
3. **Marker Parsing Safety**: All 14 standard markers parse to expected `MarkerKind`; `ChargeFlash` clamps `"0"`, `"9"`, `"abc"`, `""` safely into `1..3`; unknown marker names return `nil`.
4. **Asset ID Validation**: Accepts `"rbxassetid://12345"` and `"12345"`, rejects `""`, `"rbxassetid://0"`, `"0"`, `"-5"`, `"rbxassetid://abc"`.
5. **Boss Pose & Tilt**: `BossPoseRules.resolveBossPose("Telegraph", false, "Boss_AshWyvern", "Boss_AshWyvern_ClawSwipe_01")` returns `"Boss_AshWyvern_ClawSwipe_01"`, while 3-arg calls keep `"Boss_AshWyvern_Idle"`; `shouldUseWhiteboxTilt(true) == false` and `shouldUseWhiteboxTilt(false) == true`.
6. **Immutability**: `validateClipRegistry` never mutates caller tables.

## 6. Acceptance Criteria (Automated Tests Only)
- [ ] `AnimationContractRules.luau` (`--!strict`, zero Roblox globals) and `tests/unit/AnimationContractRules.spec.luau` implemented and passing.
- [ ] `AnimationDriver.luau` created under `ReplicatedStorage/Core/` and `ReplicatedStorage/Animations` ensured on boot.
- [ ] `BossPoseRules.luau` extended with optional `activePatternClip`, `DungeonRuntimeAdapter.luau` plays Boss clips + binds markers + disables whitebox tilt when animated.
- [ ] `CombatController.client.luau` binds all 14 standard Keyframe Markers, Hitstop track speed freeze/resume, CarryCage Idle/Walk, and Dummy Auto-Train clips.
- [ ] `FieldMobController.client.luau` and `PenWorldController.client.luau` preserve unanchored rigged child parts for animated prefabs and drive Idle/Walk/Attack/Death clips via `AnimationDriver`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + Excel/Loc checks + all Lune tests passing).
