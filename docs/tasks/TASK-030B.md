# TASK-030B: MHW Combat Runtime Adapter & Client Feel

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Claude Sonnet 5.5` *(multi-actor server/client sync across `CombatRuntimeAdapter`, `DungeonRuntimeAdapter`, and `CombatController` with live Super-Armor clashes, CC Launch/Knockdown physics, boss directional lunges, and responsive touch/PC input)*
- **Status**: DONE
- **Pillar**: BossAction / HackAndSlash (Phase 3-B of `docs/ROADMAP_V1.md`)

## 1. Goal (1-2 sentences)
Wire the pure MHW precision combat rules shipped in `TASK-030` (`Charge3`, `Tackle` super-armor, `Overcharge`, `HitstopSec`, `CameraShakePreset`, `CombatCcRules`, Boss `TrackStop`/lunge/Enrage/distinct `Stun` vs `Knockdown`) into the live Roblox server adapters and client controllers, backed by pure Lune-tested pose & feel helpers.

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau`
  - 100% pure Luau (`--!strict`, ZERO Roblox globals):
    - Resolves distinct boss pose transforms & animation clip hooks (`Neutral`, `Telegraph`, `Attacking`, `Enraged`, `Stunned` crouched groggy vs `KnockedDown` flat-on-floor toppled, `Dead`) per `docs/ASSET_SPEC.md` §1 & §6.2.
    - Computes boss arena-clamped directional lunge movement (`computeArenaClampedLunge`) so `LungingBite` (`28` studs) / `AshRoarSlam` (`14` studs) never escape the Boss Arena barrier.
    - Builds a `DungeonLayoutRules.TelegraphSpec` from a `BossCombatFSM.BossPatternConfig`'s MHW columns (`telegraphShape`, `hitboxRange`, `hitboxWidth`) with fallback to `DungeonLayoutRules.getTelegraphSpec(patternCode)`.
- `tests/unit/BossPoseAndFeel.spec.luau`
  - Pure Lune unit tests covering `BossPoseRules` (distinct `Stunned` vs `KnockedDown` transforms/clips, arena boundary clamping, NaN/negative safety, MHW pattern telegraph conversion) and `CombatFeelRules` (`getShakeForPreset`, `getHitstopForSeconds`, Reduced-VFX scaling, cameraShake off).

### Modify — Pure Config, Rules & Localization
- `src/ReplicatedStorage/Shared/Config/RemoteNames.luau`
  - Add `PlayerCcEvent = "PlayerCcEvent"`.
- `src/ReplicatedStorage/Shared/Rules/CombatFeelRules.luau`
  - Add `MAX_MOVE_HITSTOP_SEC = 0.12`, `CameraShakePreset` type, `getShakeForPreset(preset, cameraShake, reducedVfx)`, and `getHitstopForSeconds(hitstopSec, reducedVfx)`. Keep existing `MAX_HITSTOP_SEC = 0.085` and `getHitstop` / `getShakeImpulse` behavior unchanged.
- `src/localization/WildHunter.csv` (+ regenerated `src/ReplicatedStorage/Core/LocalizationKeys.luau` via `scripts/sync-content.ps1 -LocOnly`)
  - Append 3 EN+KO keys:
    - `Combat.Tackle.Btn` (`Tackle` / `태클`)
    - `Combat.SuperArmor.Popup` (`SUPER ARMOR` / `슈퍼아머`)
    - `Boss.Phase.Enraged` (`ENRAGED` / `분노`)

### Modify — Server Adapters
- `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau`
  - Accept `"Charge3"` and `"Tackle"` in `isSlot` and forward optional `chargeDamageMult` into `CombatSessionDomain.validateAndResolveHit`.
  - Add `"Tackle"` action on `CombatAction` to open a server-verified Super-Armor window (`superArmorByUser[userId]`) using `move.superArmorStartSec..superArmorEndSec` and `move.superArmorDmgMult`.
  - Track authoritative per-player `CombatCcRules.CcState` (`ccByUser[userId]`), stepped on `Heartbeat`; export `getPlayerSuperArmor(userId, now)` and `applyBossImpactToPlayer(player, input)` (firing `RemoteNames.PlayerCcEvent`); include `ccState.hasIFrame` (Getup i-frames) inside `isPlayerInvulnerable(userId, now)`; reject attack remotes while `not ccState.canAct`.
  - Forward `hitstopSec` and `cameraShakePreset` from `CombatSessionDomain` into `CombatHitBroadcast` and `PlayerBossHit`.
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
  - Maintain upright logical boss coordinates (`bossX`, `bossZ`, `bossYaw`, `lastMovedDistInPattern`) on `FloorVisual` so poses never drift `PivotTo`.
  - Build boss telegraphs from active pattern MHW columns via `BossPoseRules.telegraphSpecForPattern`.
  - Respect `runtime.boss.facingLocked` (`TrackStop`) and non-turning phases (`Stunned`/`KnockedDown`/`Dead`) in `faceBoss`.
  - Apply directional boss lunges each step using `runtime.boss.movedDistInPattern - visual.lastMovedDistInPattern` via `BossPoseRules.computeArenaClampedLunge`, and reset boss position/yaw to `bossSpawn` on `BossRespawned` / `BossReset`.
  - Route boss hits in `damageTelegraph` through `CombatRuntimeAdapter.applyBossImpactToPlayer` with the pattern's `impactType`, `knockbackDist`, `launchHeight`, `downDurationSec`, `hitstopSec`, `cameraShakePreset`, and impact direction.
  - Apply `BossPoseRules.resolveBossPose(runtime.boss.phase, runtime.boss.isEnraged)` to the whitebox boss model (distinct crouched `Stunned` vs flat-on-side `KnockedDown`, Enraged highlight/tint, plus model attributes `BossPhase`, `IsEnraged`, `BossAnimClip`) and expose `isEnraged` in `bossHudFor`.
  - Forward optional `hitstopSec` and `cameraShakePreset` from `PlayerBossHit` into `CombatHitBroadcast`.

### Modify — Client Controllers
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/CameraShakeDriver.luau`
  - Add `CameraShakeDriver.triggerPreset(preset: CombatFeelRules.CameraShakePreset)` respecting `cameraShake` and `reducedVfx` settings.
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
  - Support 3-stage Greatsword Charge bar (`Charge3` max goal when present), `ChargeFlash:1/2/3` & `ChargeOvercharged` visual/SFX cues, and pass `chargeDamageMult = fsmState.lastChargeDamageMult` on all `Hit*` payloads.
  - Wire Shoulder `Tackle` input: PC `MouseButton2` (RMB) or `C` key, plus a responsive `Tackle` touch button inside `TouchCombatPad` (visible only when `config.moves.Tackle ~= nil`, zero overlap with Attack/Dodge/Skills). Fire `CombatAction("Tackle", {})` on `MoveStarted:Tackle`; support `Hold LMB -> Tackle -> keep holding LMB -> Charging` chaining with preserved `chargeStep`; show amber Super-Armor highlight during `SuperArmorStart..SuperArmorEnd`.
  - Apply per-move `hitstopSec` & `cameraShakePreset` from `CombatHitBroadcast` (with fallback to `NormalHit`/`CritHit`), freezing **both** `activeTrack` AND local FSM/movement stepping for the hitstop window so whitebox hits have tactile impact feel.
  - Listen to `RemoteNames.PlayerCcEvent`, step local `CombatCcRules.CcState` on `RenderStepped`, apply parabolic Launch/Knockback horizontal & vertical motion, cancel active attack/charge on CC interruption, lock combat inputs while `not ccState.canAct`, play `ccState.animClipName` if available, show `SUPER ARMOR` / `EVADED!` popups, and highlight Getup i-frames.
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau`
  - Parse optional `isEnraged: boolean` on `BossHud` and show `Boss_Phase_Enraged` (crimson tint) on the boss phase label when enraged (unless overridden by `Dead`/`Respawning`/`Stunned`/`KnockedDown`/`Telegraph`).

### Out of Scope (Do NOT touch)
- Excel data sheets (`*.xlsx` / `*.txt`) — already finalized in `TASK-030`.
- Pure FSM/Domain files (`CombatActionFSM.luau`, `CombatCcRules.luau`, `BossCombatFSM.luau`, `CombatSessionDomain.luau`, `DungeonRuntimeDomain.luau`, `FieldMobDomain.luau`) — already verified in `TASK-030`.
- Zone 1 spatial map layout / boss entrance gate (`TASK-031`) and real 3D Prefab / Animation asset swapping (`TASK-032`–`TASK-034`).

## 3. Architecture & Safety Constraints
- **Pure Logic Boundary**: `BossPoseRules.luau` and `CombatFeelRules.luau` MUST begin with `--!strict`, contain **ZERO** Roblox globals, never mutate caller inputs, and sanitize `NaN` / `±Inf` / negative inputs.
- **Responsive UI Rule**: The mobile `Tackle` button MUST stay strictly inside `TouchCombatPad` (`300×280`, bottom-right combat zone), `Visible` only when `InputMode == "Touch"` AND `config.moves.Tackle ~= nil`, with zero overlap against `Attack`, `Dodge`, `TouchSpecial`, `TouchSkill1`, `TouchSkill2` (recommended slot: `UDim2.new(1, -224, 1, -8)`, size `68×68`).
- **Localization Rule**: No hardcoded player-facing strings; use `LocalizationKeys.Combat_Tackle_Btn`, `LocalizationKeys.Combat_SuperArmor_Popup`, `LocalizationKeys.Boss_Phase_Enraged` synced via `scripts/sync-content.ps1 -LocOnly`.
- **Whitebox-Safe Audio/VFX/Anim**: Missing Animation assets or blank `SoundDataSheet` IDs must degrade silently with zero console warnings, and all camera shake / hitstop / flash highlights must respect `ClientSettingsStore` (`cameraShake`, `reducedVfx`, `showDamageText`) and clean up on `CharacterAdded` / `Destroying`.

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau`
```luau
--!strict
local BossPoseRules = {}

export type BossPoseId = "Neutral" | "Telegraph" | "Attacking" | "Enraged" | "Stunned" | "KnockedDown" | "Dead"

export type BossPoseTransform = {
	poseId: BossPoseId,
	rootOffsetY: number,
	pitchDeg: number,
	rollDeg: number,
	animClipName: string,
	statusTint: "None" | "Amber" | "Cyan" | "Crimson",
}

function BossPoseRules.resolveBossPose(
	phase: string,
	isEnraged: boolean,
	bossPrefix: string?
): BossPoseTransform

function BossPoseRules.computeArenaClampedLunge(
	originX: number,
	originZ: number,
	dirX: number,
	dirZ: number,
	moveDelta: number,
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	bossMargin: number?
): (number, number)

function BossPoseRules.telegraphSpecForPattern(
	pattern: BossCombatFSM.BossPatternConfig
): DungeonLayoutRules.TelegraphSpec

return BossPoseRules
```

#### Rules for `BossPoseRules`
1. **`resolveBossPose(phase, isEnraged, bossPrefix)`** (default `bossPrefix = "Boss_AshWyvern"`):
   - `"Dead"` -> `poseId = "Dead"`, `rootOffsetY = 0`, `pitchDeg = 0`, `rollDeg = 0`, `animClipName = prefix .. "_Death"`, `statusTint = "None"`.
   - `"KnockedDown"` -> `poseId = "KnockedDown"`, `rootOffsetY = -1.7`, `pitchDeg = 0`, `rollDeg = 85`, `animClipName = prefix .. "_Knockdown_Loop"`, `statusTint = "Cyan"` *(flat-on-floor toppled pose exposing Head/Horn/Tail at ground level)*.
   - `"Stunned"` -> `poseId = "Stunned"`, `rootOffsetY = -0.35`, `pitchDeg = 22`, `rollDeg = 0`, `animClipName = prefix .. "_Stun_Loop"`, `statusTint = "Amber"` *(distinct crouched/reeling groggy stance)*.
   - `"Telegraph"` -> `poseId = "Telegraph"`, `rootOffsetY = 0`, `pitchDeg = -8`, `rollDeg = 0`, `animClipName = prefix .. "_Idle"`, `statusTint = if isEnraged then "Crimson" else "None"`.
   - `"Active"` / `"Recovery"` -> `poseId = "Attacking"`, `rootOffsetY = 0`, `pitchDeg = 10`, `rollDeg = 0`, `animClipName = prefix .. "_Idle"`, `statusTint = if isEnraged then "Crimson" else "None"`.
   - Else (`"Idle"` or unknown) -> `poseId = if isEnraged then "Enraged" else "Neutral"`, `rootOffsetY = 0`, `pitchDeg = 0`, `rollDeg = 0`, `animClipName = prefix .. "_Idle"`, `statusTint = if isEnraged then "Crimson" else "None"`.
2. **`computeArenaClampedLunge(...)`**:
   - Sanitize non-finite inputs -> return `(originX, originZ)` if invalid or `moveDelta <= 0`.
   - Normalize `(dirX, dirZ)` (fallback `(0, 1)` if near-zero length).
   - Advance `(nextX, nextZ) = (originX + nx * moveDelta, originZ + nz * moveDelta)`.
   - Compute `maxRadius = math.max(0, arenaRadius - math.max(0, bossMargin or 6))`.
   - If distance from `(arenaCenterX, arenaCenterZ)` exceeds `maxRadius`, project `(nextX, nextZ)` onto the circle of radius `maxRadius` centered at `(arenaCenterX, arenaCenterZ)`.
3. **`telegraphSpecForPattern(pattern)`**:
   - Start from `fallback = DungeonLayoutRules.getTelegraphSpec(pattern.patternCode)`.
   - If `pattern.telegraphShape` and positive `pattern.hitboxRange` are present:
     - `"Circle"` or `"Ring"` -> `{ shape = "Circle", radius = range, length = range, width = range, halfAngleDeg = 180 }`
     - `"Line"` -> `{ shape = "Rect", radius = range, length = range, width = positiveOr(pattern.hitboxWidth, fallback.width), halfAngleDeg = 20 }`
     - `"Cone"` -> `{ shape = "Cone", radius = range, length = range, width = fallback.width, halfAngleDeg = math.clamp(positiveOr(pattern.hitboxWidth, fallback.halfAngleDeg * 2) * 0.5, 5, 180) }`
   - Otherwise return `fallback`.

### 4.2 `CombatFeelRules.luau` Extensions
```luau
export type CameraShakePreset = "None" | "Light" | "Medium" | "Heavy" | "Ultra"
CombatFeelRules.MAX_MOVE_HITSTOP_SEC = 0.12

function CombatFeelRules.getShakeForPreset(
	preset: CameraShakePreset | string?,
	cameraShake: boolean?,
	reducedVfx: boolean?
): ShakeImpulse

function CombatFeelRules.getHitstopForSeconds(
	hitstopSec: number?,
	reducedVfx: boolean?
): HitstopSpec
```
- Preset profiles:
  - `"None"` -> `{ amplitudeStuds = 0, durationSec = 0, frequencyHz = 0 }`
  - `"Light"` -> `{ amplitudeStuds = 0.14, durationSec = 0.10, frequencyHz = 26 }`
  - `"Medium"` -> `{ amplitudeStuds = 0.30, durationSec = 0.15, frequencyHz = 24 }`
  - `"Heavy"` -> `{ amplitudeStuds = 0.55, durationSec = 0.22, frequencyHz = 22 }`
  - `"Ultra"` -> `{ amplitudeStuds = 0.85, durationSec = 0.30, frequencyHz = 20 }`
- `getHitstopForSeconds(hitstopSec, reducedVfx)`:
  - Non-finite or `<= 0` -> `{ durationSec = 0, timeScale = 1 }`.
  - Scale by `0.5` when `reducedVfx == true`, clamp duration to `[0, MAX_MOVE_HITSTOP_SEC]`.
  - `timeScale`: `0.06` if raw `>= 0.08`, `0.12` if raw `>= 0.05`, else `0.22`.

### 4.3 Server/Client Remote Contracts
1. **`CombatAction` (`"Tackle"`, `{}`)**:
   - Server validates player is not carrying a cage, `ccState.canAct == true`, equipped weapon has `config.moves.Tackle`, and `saEnd > saStart`.
   - Opens `superArmorByUser[userId] = { startAt = now + saStart, endAt = now + saEnd, dmgMult = saDmgMult }`.
   - Rate-limit `Tackle` in `RequestGate` (`0.25s`).
2. **`PlayerCcEvent` (Server -> Target Client)**:
   ```luau
   {
       phase = outcome.state.phase,
       impactType = input.impactType,
       appliedDamage = outcome.appliedDamage,
       evaded = outcome.evaded,
       resistedBySuperArmor = outcome.resistedBySuperArmor,
       interruptedAction = outcome.interruptedAction,
       impactDirX = outcome.state.impactDir.x,
       impactDirZ = outcome.state.impactDir.z,
       knockbackDist = input.knockbackDist or 0,
       launchHeight = input.launchHeight or 0,
       downDurationSec = input.downDurationSec or 0,
       hitstopSec = input.hitstopSec or 0,
       cameraShakePreset = input.cameraShakePreset or "Medium",
   }
   ```
3. **`CombatHitBroadcast` Additive Fields**:
   - Keep all existing fields unchanged; optionally include `hitstopSec: number?` and `cameraShakePreset: string?`.

## 5. Edge Cases to Verify
1. **Stun vs Knockdown Pose Distinction**: `BossPoseRules.resolveBossPose("Stunned", false)` and `BossPoseRules.resolveBossPose("KnockedDown", false)` MUST return distinct `poseId`, `pitchDeg`, `rollDeg`, `rootOffsetY`, `statusTint`, and `animClipName` (`_Stun_Loop` vs `_Knockdown_Loop`).
2. **Arena Boundary Clamping**: A 28-stud `LungingBite` starting near the edge of a 64-stud arena MUST clamp cleanly to `arenaRadius - bossMargin` (`58` studs from center) without NaN or clipping outside the barrier.
3. **CarryCage Priority**: Carrying a Capture Cage continues to block attacks AND `"Tackle"` on both client and server, while keeping Boss/Mob aggro immunity intact.
4. **Getup & Super-Armor Server Authority**:
   - While player is in `Getup` i-frames (`ccState.hasIFrame == true`), `CombatRuntimeAdapter.isPlayerInvulnerable` returns `true` and a follow-up boss hit is evaded (`0` damage).
   - During Greatsword `Tackle` super-armor window, `applyBossImpactToPlayer` deals `50%` boss damage, does NOT enter `Launched`/`KnockedDown`, and sends `resistedBySuperArmor = true` to the client.
5. **Input & Settings Hygiene**:
   - `Tackle` button / RMB / `C` does nothing on weapons without `config.moves.Tackle` (Hammer, DualBlades, Staff) and does nothing while `not ccState.canAct`.
   - `CameraShakeDriver.triggerPreset("Ultra")` produces `0` shake when `cameraShake == false`, and `0.4x` amplitude when `reducedVfx == true`.
   - Re-entering Lobby or respawning resets client `ccState = CombatCcRules.createNone()`, clears highlights/hitstop, and restores `WalkSpeed`/`AutoRotate`.
6. **Zero Regression**: All 305 existing tests + new `BossPoseAndFeel.spec.luau` pass, and `sync_tables.py --check` + `sync_localization.py --check` exit `0`.

## 6. Acceptance Criteria (Automated Tests Only)
- [x] `src/ReplicatedStorage/Shared/Rules/BossPoseRules.luau` and `tests/unit/BossPoseAndFeel.spec.luau` created and passing (`--!strict`, zero Roblox globals).
- [x] `CombatFeelRules.luau` extended with `getShakeForPreset` & `getHitstopForSeconds` with zero regression on `CombatFeelRules.spec.luau`.
- [x] `src/localization/WildHunter.csv` updated with the 3 new EN+KO keys and synced via `scripts/sync-content.ps1 -LocalizationOnly`.
- [x] `RemoteNames.luau`, `CombatRuntimeAdapter.luau`, `DungeonRuntimeAdapter.luau`, `CameraShakeDriver.luau`, `CombatController.client.luau`, and `DungeonHudController.client.luau` updated cleanly with `--!strict` and passing `selene` + `stylua`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
