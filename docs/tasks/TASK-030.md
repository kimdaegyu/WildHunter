# TASK-030: MHW Precision Combat Tables, Player CC Rules & Boss Clash Core

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Claude Sonnet 5.5` *(multi-table MHW schema extension, coordinated pure-Luau FSM upgrades across player Charge3/Tackle/CC & boss Enrage/Cooldown/PartBreak patterns, and zero-regression compatibility across 283 existing tests)*
- **Status**: DONE
- **Pillar**: BossAction / HackAndSlash (Phase 3-A of `docs/ROADMAP_V1.md`)

## 1. Goal (1-2 sentences)
Extend the three combat Excel tables (`WeaponMoveDataSheet.xlsx`, `BossPatternDataSheet.xlsx`, `MonsterDataSheet.xlsx`) with the **Monster Hunter: World** precision combat columns specified in `docs/DATA_SCHEMA.md` (including Greatsword `Charge3` True Charged Slash & `Tackle` shoulder bash), implement pure-Luau **`CombatCcRules`** (Hitstun / Knockback / Launch / Knockdown / Getup i-frames / Super-Armor clash), and upgrade `CombatActionFSM`, `BossCombatFSM`, `CombatTableLoader`, `DungeonTableLoader`, `CombatSessionDomain`, and `DungeonRuntimeDomain` with deterministic Lune unit & Boss Clash simulation tests.

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Rules/CombatCcRules.luau`
  - 100% pure Luau (`--!strict`, ZERO Roblox globals) implementing player crowd-control states (`None` / `Flinch` / `Knockback` / `Launched` / `KnockedDown` / `Getup` / `RoarStun`), Getup i-frames (anti-stunlock), Super-Armor damage reduction & CC immunity, parabolic launch/knockback displacement stepping, and mutual Player-vs-Boss clash resolution.
- `tests/unit/CombatCcRules.spec.luau`
  - Pure Lune unit tests covering every CC reaction, Dodge/Getup i-frame immunity, Super-Armor resistance & damage reduction, Launch -> Knockdown -> Getup -> None full timeline, invalid/NaN/negative input safety, and mutual clash scenarios.
- `tests/sim/BossClashSim.spec.luau`
  - Deterministic Lune simulation verifying MHW combat tables integrity, Greatsword 3-stage charge (`Charge1` -> `Charge2` -> `Charge3`) + Overcharge penalty + Shoulder `Tackle` super-armor clash against `AshWyvern` `LungingBite` charge, Boss Enrage (`<= 40% HP`) speed/damage escalation, distinct grounded `Stun` (`5.5s`) vs flat-on-floor `Knockdown` (`7.0s`), `Tail` part-break disabling `TailSweep`, and per-pattern cooldown variety.

### Modify — Excel Data Sheets (edit `.xlsx`, then run `scripts/sync-content.ps1 -TablesOnly` to regenerate `.txt`)
- `src/ReplicatedStorage/Shared/Table/WeaponMoveDataSheet.xlsx` (+ regenerated `WeaponMoveDataSheet.txt`)
  - Append the 18 MHW precision columns from `docs/DATA_SCHEMA.md` §4 to all 32 existing rows (keeping existing base columns untouched).
  - Append **2 new Greatsword rows**: `10109` (`Charge3` — True Charged Slash) and `10110` (`Tackle` — Shoulder Tackle with Super-Armor) -> **34 total rows**.
- `src/ReplicatedStorage/Shared/Table/BossPatternDataSheet.xlsx` (+ regenerated `BossPatternDataSheet.txt`)
  - Append the 19 MHW precision columns from `docs/DATA_SCHEMA.md` §11 to all 4 existing `AshWyvern` rows (`1..4`: `ClawSwipe`, `TailSweep`, `LungingBite`, `AshRoarSlam`), keeping all existing base columns untouched.
- `src/ReplicatedStorage/Shared/Table/MonsterDataSheet.xlsx` (+ regenerated `MonsterDataSheet.txt`)
  - Append the 6 MHW boss tuning columns from `docs/DATA_SCHEMA.md` §9 (`StunDurationSec`, `KnockdownDurationSec`, `EnrageHpRatio`, `EnrageSpeedMult`, `EnrageDamageMult`, `HeadHitHeightStuds`) to all 4 existing rows (`1`, `2`, `3`, `101`), keeping all existing columns untouched.

### Modify — Pure Luau Config, Rules & Domain (100% pure Luau, `--!strict`)
- `src/ReplicatedStorage/Shared/Rules/CombatActionFSM.luau`
  - Extend `MoveSlot` (`"Charge3" | "Tackle"`), `InputType` (`"Tackle"`), optional MHW fields on `MoveConfig`, and `CombatState`/`StepResult` (`hasSuperArmor`, `superArmorDmgMult`, `chargeStep`, `lastReleaseOvercharged`, `lastChargeDamageMult`).
  - Support 3-stage Charge (`Charge1` -> `Charge2` -> `Charge3`), `ChargeFlash:1/2/3` events, Overcharge penalty (`overchargeSec` / `overchargeMult`), Shoulder `Tackle` (from `Charging` / `Idle` / `Attacking` cancel windows) advancing `chargeStep`, `SuperArmorStart`/`SuperArmorEnd` windows, and `moveStartSec..moveEndSec` lunge interpolation.
- `src/ReplicatedStorage/Shared/Config/CombatTableLoader.luau`
  - Add `"Charge3"` and `"Tackle"` to `MOVE_SLOTS` and parse all 18 optional MHW columns with `DATA_SCHEMA.md` §4 defaults (fully backward-compatible with legacy synthetic rows).
- `src/ReplicatedStorage/Shared/Rules/BossCombatFSM.luau`
  - Add optional MHW fields to `BossPatternConfig`, optional `BossTuningOptions` 5th param to `createInitial`, optional `PatternSelectContext` 4th param to `choosePattern`, Enrage trigger (`isEnraged`, `triggeredEnrage`), per-boss `stunDurationSec`/`knockdownDurationSec`, `TrackStop` facing-lock event, enraged tempo scaling (`enrageSpeedMult`), and `computePatternMoveDelta`.
- `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau`
  - Parse the 6 optional MHW columns on `MonsterConfig` and 19 optional MHW columns on `BossPatternConfig` with safe defaults for legacy synthetic rows.
- `src/ServerScriptService/Server/Domain/CombatSessionDomain.luau`
  - Accept `"Charge3"` and `"Tackle"` in `isSlot`, apply optional `chargeDamageMult` (overcharge multiplier) on `HitValidationInput`, and surface move feel/impact metadata (`hitstopSec`, `cameraShakePreset`, `impactType`, `knockbackDist`, `launchHeight`) on `HitValidationResult`.
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau`
  - Pass `MonsterConfig` MHW tuning options into `BossCombatFSM.createInitial`, track per-floor `patternCooldownUntil`, pass `PatternSelectContext` (`hpRatio`, `isEnraged`, `brokenParts`, `cooldownUntil`, `now`) to `BossCombatFSM.choosePattern`, apply `enrageDamageMult` on `BossHitStart`, and attach pattern impact/feel metadata (`impactType`, `knockbackDist`, `launchHeight`, `downDurationSec`, `hitstopSec`, `cameraShakePreset`, `moveDist`) to `FloorStepEvent`.

### Modify — Existing Tests (Update Count Assertions Only — Do NOT Weaken Behavioral Checks)
- `tests/unit/CombatTableLoader.spec.luau`
  - Expect `Greatsword` to have `10` move slots (the 8 base slots + `Charge3` + `Tackle`) and the other 3 weapons to keep `8` slots.
- `tests/sim/CombatTimelines.spec.luau`
  - Update `#data.moveRows` and `seen` move count assertions from `32` to `34` (verifying `Greatsword` `Charge3` & `Tackle` rows alongside all 32 existing moves).

### Out of Scope (Do NOT touch)
- Roblox Server Adapters (`CombatRuntimeAdapter.luau`, `DungeonRuntimeAdapter.luau`, `FieldMobDomain.luau`) and Client Controllers (`CombatClientController.luau`, `CameraShakeDriver.luau`, `DungeonHudController.luau`) — runtime physics, animations, and client hitstop/CC feel belong to **`TASK-030B`**.
- `src/localization/WildHunter.csv`, `SoundDataSheet.xlsx`, `ConstDataSheet.xlsx`, `DungeonDataSheet.xlsx`, and all Economy/Equipment tables.

## 3. Architecture & Safety Constraints
- **Excel-First Content Pipeline**: Always edit `.xlsx` directly (via Python `openpyxl`) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` to regenerate `.txt`. Never hand-edit `.txt` files.
- **100% Pure Logic Boundary**: Every file touched under `Shared/Rules/`, `Shared/Config/`, and `Server/Domain/` MUST begin with `--!strict`, contain **ZERO** Roblox globals (`game`, `workspace`, `RunService`, `Players`, `Vector3`, `CFrame`, `Instance`), and NEVER mutate caller inputs.
- **Strict Backward Compatibility**:
  - `BossCombatFSM.createInitial(maxHp, stunThreshold, knockdownThreshold, parts)` called with 4 args MUST keep legacy defaults `stunDurationSec = 3`, `knockdownDurationSec = 3.5`, `enrageHpRatio = 0`, `enrageSpeedMult = 1`, `enrageDamageMult = 1` so `tests/unit/BossCombatFSM.spec.luau` passes unchanged.
  - `BossCombatFSM.choosePattern(patterns, targetDistance, rng)` called with 3 args MUST keep legacy range+weight behavior unchanged.
  - Synthetic `MoveConfig` / `BossPatternConfig` tables without optional MHW fields MUST work cleanly via safe defaults so `tests/unit/CombatActionFSM.spec.luau`, `tests/unit/CombatSessionDomain.spec.luau`, `tests/unit/DungeonTableLoader.spec.luau`, `tests/unit/DungeonRuntimeDomain.spec.luau`, and `tests/sim/BossTimelines.spec.luau` pass unchanged.

## 4. Specification & Data Contracts

### 4.1 Excel Sheet Extensions

#### A. `MonsterDataSheet.xlsx` (append 6 columns after `PrefabName`, or before `PrefabName` — header-keyed)
Use exact column names from `docs/DATA_SCHEMA.md` §9:

| `Id` | `StunDurationSec` | `KnockdownDurationSec` | `EnrageHpRatio` | `EnrageSpeedMult` | `EnrageDamageMult` | `HeadHitHeightStuds` |
|---|---|---|---|---|---|---|
| `1` (`MossSlime`) | `0` | `0` | `0` | `1.0` | `1.0` | `2.0` |
| `2` (`FangBoar`) | `0` | `0` | `0` | `1.0` | `1.0` | `2.8` |
| `3` (`CaveStalker`) | `0` | `0` | `0` | `1.0` | `1.0` | `3.5` |
| `101` (`AshWyvern`) | `5.5` | `7.0` | `0.40` | `1.15` | `1.20` | `5.0` |

#### B. `BossPatternDataSheet.xlsx` (append 19 columns to existing rows `1..4`)
Keep all existing 14 base columns (`Id..AnimClipName`) unchanged. Populate the 19 MHW columns (`docs/DATA_SCHEMA.md` §11):

| `Id` (`PatternCode`) | `PatternCategory` | `MoveDist` | `MoveStartSec` | `MoveEndSec` | `TrackStopSec` | `TelegraphShape` | `HitboxRange` | `HitboxWidth` | `ImpactType` | `KnockbackDist` | `LaunchHeight` | `DownDurationSec` | `HitstopSec` | `CameraShakePreset` | `CooldownSec` | `MinHpRatio` | `MaxHpRatio` | `EnrageWeightMult` | `RequiredUnbrokenPart` |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| `1` (`ClawSwipe`) | `Melee` | `4.0` | `0.42` | `0.70` | `0.38` | `Cone` | `14.0` | `110` | `Knockback` | `10.0` | `0` | `0` | `0.04` | `Medium` | `0` | `0.0` | `1.0` | `1.0` | *(blank)* |
| `2` (`TailSweep`) | `Melee` | `0` | `0.65` | `0.92` | `0.50` | `Cone` | `22.0` | `180` | `Knockdown` | `16.0` | `0` | `1.2` | `0.06` | `Heavy` | `4.0` | `0.0` | `1.0` | `1.2` | `Tail` |
| `3` (`LungingBite`) | `Charge` | `28.0` | `0.60` | `1.05` | `0.50` | `Line` | `34.0` | `12.0` | `Launch` | `22.0` | `10.0` | `1.4` | `0.08` | `Heavy` | `6.0` | `0.0` | `1.0` | `1.5` | *(blank)* |
| `4` (`AshRoarSlam`) | `LeapSlam` | `14.0` | `0.55` | `0.95` | `0.60` | `Circle` | `26.0` | `26.0` | `Launch` | `24.0` | `12.0` | `1.6` | `0.09` | `Ultra` | `8.0` | `0.0` | `0.85` | `1.8` | *(blank)* |

*(Note: `ClawSwipe` has `CooldownSec = 0`, `MaxHpRatio = 1.0`, blank `RequiredUnbrokenPart` so it always remains eligible at full HP in `DungeonRuntimeDomain.spec.luau`.)*

#### C. `WeaponMoveDataSheet.xlsx` (append 18 columns to all 32 existing rows + add 2 new Greatsword rows)
1. **New Greatsword Rows (`10109`, `10110`)**:
   - `10109` (`Charge3` — True Charged Slash):
     - Base columns: `WeaponType=Greatsword`, `MoveSlot=Charge3`, `MotionValue=4.8`, `StunDamage=44`, `KnockdownDamage=78`, `PartBreakMult=2.1`, `GaugeDelta=55`, `ChargeSec=2.05`, `CooldownSec=0`, `AttackMoveDist=9.5`, `HitStartSec=0.28`, `HitEndSec=0.56`, `ComboWindowSec=0`, `DodgeCancelSec=0.74`, `RecoveryEndSec=1.18`, `AnimClipName=Player_Greatsword_Charge_03`
     - MHW columns: `ChargeLevel=3`, `OverchargeSec=0.45`, `OverchargeMult=0.80`, `MoveStartSec=0.10`, `MoveEndSec=0.50`, `HitboxShape=Arc`, `HitboxRange=14.0`, `HitboxWidthDeg=120`, `HitCount=2`, `SuperArmorStartSec=0`, `SuperArmorEndSec=0`, `SuperArmorDmgMult=1.0`, `HitstopSec=0.09`, `CameraShakePreset=Ultra`, `ImpactType=Launch`, `KnockbackDist=12.0`, `LaunchHeight=5.0`, `CancelToSlots=Dodge`
   - `10110` (`Tackle` — Shoulder Tackle):
     - Base columns: `WeaponType=Greatsword`, `MoveSlot=Tackle`, `MotionValue=0.85`, `StunDamage=42`, `KnockdownDamage=24`, `PartBreakMult=1.0`, `GaugeDelta=15`, `ChargeSec=0`, `CooldownSec=0`, `AttackMoveDist=7.0`, `HitStartSec=0.10`, `HitEndSec=0.34`, `ComboWindowSec=0.36`, `DodgeCancelSec=0.42`, `RecoveryEndSec=0.58`, `AnimClipName=Player_Greatsword_Tackle_01`
     - MHW columns: `ChargeLevel=0`, `OverchargeSec=0`, `OverchargeMult=1.0`, `MoveStartSec=0.04`, `MoveEndSec=0.32`, `HitboxShape=Box`, `HitboxRange=8.5`, `HitboxWidthDeg=6.0`, `HitCount=1`, `SuperArmorStartSec=0.04`, `SuperArmorEndSec=0.40`, `SuperArmorDmgMult=0.50`, `HitstopSec=0.06`, `CameraShakePreset=Medium`, `ImpactType=Heavy`, `KnockbackDist=7.0`, `LaunchHeight=0`, `CancelToSlots=Dodge;ChargeStart`
2. **MHW Extension Columns on Existing 32 Rows**:
   - Populate clean, sensible MHW values for all 32 existing rows respecting invariants:
     - `0 <= MoveStartSec < MoveEndSec <= HitEndSec` (so existing `CombatTimelines.spec.luau` distance assertions at `ComboWindowSec`/`RecoveryEndSec` remain exact!).
     - `Charge1`: `ChargeLevel=1`, `OverchargeSec=0.45`, `OverchargeMult=0.85`; `Charge2`: `ChargeLevel=2`, `OverchargeSec=0.45`, `OverchargeMult=0.80` (for Greatsword/Hammer; `0` or tuned for DualBlades/Staff); non-charge slots: `ChargeLevel=0`, `OverchargeSec=0`, `OverchargeMult=1.0`.
     - `Greatsword` `Normal1..3`, `Charge1..2`: include `Dodge;Tackle` in `CancelToSlots`; `HitstopSec` scaled by weight (`0.03` DualBlades/Staff light -> `0.05–0.08` Greatsword/Hammer heavy -> `0.09` `Charge3`/`Special`).
     - `CameraShakePreset` in `None|Light|Medium|Heavy|Ultra`, `HitboxShape` in `Arc|Box|Line|Sphere`, `ImpactType` in `Light|Heavy|Launch|Knockdown`.

### 4.2 `src/ReplicatedStorage/Shared/Rules/CombatCcRules.luau`
```luau
--!strict
local CombatCcRules = {}

export type Vec2 = { x: number, z: number }
export type CcPhase = "None" | "Flinch" | "Knockback" | "Launched" | "KnockedDown" | "Getup" | "RoarStun"
export type ImpactType = "Flinch" | "Knockback" | "Launch" | "Knockdown" | "RoarStun"

export type CcState = {
	phase: CcPhase,
	elapsedSec: number,
	durationSec: number,
	downDurationSec: number,
	getupDurationSec: number,
	getupIFrameEndSec: number,
	launchHeight: number,
	knockbackDist: number,
	movedDist: number,
	impactDir: Vec2,
	hasIFrame: boolean,
	canAct: boolean,
	animClipName: string,
}

export type ImpactInput = {
	impactType: ImpactType,
	rawDamage: number,
	impactDir: Vec2?,
	knockbackDist: number?,
	launchHeight: number?,
	downDurationSec: number?,
	targetHasIFrame: boolean?,
	targetHasSuperArmor: boolean?,
	targetSuperArmorDmgMult: number?,
}

export type ImpactOutcome = {
	state: CcState,
	appliedDamage: number,
	evaded: boolean,
	resistedBySuperArmor: boolean,
	interruptedAction: boolean,
	events: { string },
}

export type CcStepResult = {
	state: CcState,
	displacementX: number,
	displacementZ: number,
	heightY: number,
	hasIFrame: boolean,
	canAct: boolean,
	events: { string },
}

export type ClashInput = {
	playerDamage: number,
	playerStunDamage: number,
	playerHasIFrame: boolean,
	playerHasSuperArmor: boolean,
	playerSuperArmorDmgMult: number?,
	bossRawDamage: number,
	bossImpactType: ImpactType,
	bossKnockbackDist: number?,
	bossLaunchHeight: number?,
	bossDownDurationSec: number?,
	bossImpactDir: Vec2?,
}

export type ClashOutcome = {
	playerOutcome: ImpactOutcome,
	playerHitLanded: boolean,
	playerDamageDealt: number,
	playerStunDealt: number,
	clashedWithSuperArmor: boolean,
}

function CombatCcRules.createNone(): CcState
function CombatCcRules.applyImpact(state: CcState, input: ImpactInput): ImpactOutcome
function CombatCcRules.step(state: CcState, dt: number): CcStepResult
function CombatCcRules.resolveClash(playerCc: CcState, input: ClashInput): ClashOutcome

return CombatCcRules
```

#### CC Rules & Timings
1. **Default Durations**: `FLINCH_SEC = 0.35`, `KNOCKBACK_SEC = 0.45`, `LAUNCH_AIR_SEC = 0.65`, `DEFAULT_DOWN_SEC = 1.2`, `ROAR_STUN_SEC = 1.1`, `GETUP_SEC = 0.60`, `GETUP_IFRAME_END_SEC = 0.45`.
2. **AnimClipName Mapping** (`docs/ASSET_SPEC.md` §6.2): `None -> ""`, `Flinch / Knockback / RoarStun -> "Player_Common_Hit"`, `Launched -> "Player_Common_Launch"`, `KnockedDown -> "Player_Common_Knockdown"`, `Getup -> "Player_Common_Getup"`.
3. **Priority Order in `applyImpact`**:
   - If `input.targetHasIFrame == true` OR `state.hasIFrame == true` (includes `Getup` i-frames): return unchanged `state`, `appliedDamage = 0`, `evaded = true`, `resistedBySuperArmor = false`, `interruptedAction = false`, `events = { "CcEvaded" }`.
   - Else if `input.targetHasSuperArmor == true`: clamp `mult = math.clamp(finiteOr(input.targetSuperArmorDmgMult, 1), 0, 1)`, return unchanged `state`, `appliedDamage = nonNeg(rawDamage) * mult`, `evaded = false`, `resistedBySuperArmor = true`, `interruptedAction = false`, `events = { "SuperArmorTanked" }`.
   - Else: transition `state` to target phase (`Launch -> Launched`, `Knockdown -> KnockedDown`, `Flinch -> Flinch`, `Knockback -> Knockback`, `RoarStun -> RoarStun`), `appliedDamage = nonNeg(rawDamage)`, `interruptedAction = true`, `events = { "CcEntered:" .. phase }`.
4. **Timeline Progression in `step(state, dt)`** (handle multi-phase crossing cleanly in a bounded loop, immutable):
   - `Launched`: moves horizontally along `impactDir` up to `knockbackDist` over `LAUNCH_AIR_SEC`; `heightY = launchHeight * 4 * u * (1 - u)` (`u = elapsed / duration`, peak at `u = 0.5`). On completion -> `"Landed"`, transitions to `KnockedDown` (if `downDurationSec > 0`) else `Getup`.
   - `Knockback`: moves horizontally along `impactDir` up to `knockbackDist` over `KNOCKBACK_SEC`, `heightY = 0`. On completion -> `None` + `"CcEnded"`.
   - `Flinch` / `RoarStun`: stationary; on completion -> `None` + `"CcEnded"`.
   - `KnockedDown`: stationary on ground (`heightY = 0`); on completion -> `Getup` (`hasIFrame = true`, `events += "GetupStarted"`).
   - `Getup`: `hasIFrame = elapsed < getupIFrameEndSec` (emit `"GetupIFrameEnd"` when crossing `getupIFrameEndSec`); on completion -> `None` (`canAct = true`, `hasIFrame = false`, `"CcEnded"`).
5. **`resolveClash(playerCc, input)`**:
   - Run `playerOutcome = CombatCcRules.applyImpact(playerCc, ...)`.
   - `playerHitLanded = not playerOutcome.interruptedAction` (i.e., player's hit connects if they evaded or tanked with super-armor; if interrupted/launched without super-armor, their swing is interrupted).
   - `clashedWithSuperArmor = playerOutcome.resistedBySuperArmor`.

### 4.3 `CombatActionFSM.luau` & `CombatTableLoader.luau` Extensions
1. **Types**:
   - `export type MoveSlot = "Normal1" | "Normal2" | "Normal3" | "Charge1" | "Charge2" | "Charge3" | "Tackle" | "Special" | "Skill1" | "Skill2"`
   - `export type InputType = "NormalAttack" | "ChargeStart" | "ChargeRelease" | "ChargeCancel" | "Tackle" | "Dodge" | "Special" | "Skill1" | "Skill2"`
   - `export type HitboxShape = "Arc" | "Box" | "Line" | "Sphere"`
   - `export type CameraShakePreset = "None" | "Light" | "Medium" | "Heavy" | "Ultra"`
   - `export type MoveImpactType = "Light" | "Heavy" | "Launch" | "Knockdown"`
   - Add the 18 optional MHW fields to `MoveConfig` (all `?` so legacy callers remain valid).
   - Add to `CombatState`: `hasSuperArmor: boolean`, `superArmorDmgMult: number`, `chargeStep: number`, `lastReleaseOvercharged: boolean`, `lastChargeDamageMult: number`.
   - Add to `StepResult`: `hasSuperArmor: boolean`, `superArmorDmgMult: number`.
2. **3-Stage Charge, `ChargeFlash` & Overcharge**:
   - While `Charging`:
     - Effective charge thresholds scale by `modifiers.chargeTimeMult`.
     - `step()` emits `"ChargeFlash:1"`, `"ChargeFlash:2"`, `"ChargeFlash:3"` when `chargeElapsed` crosses `Charge1`/`Charge2`/`Charge3` thresholds (only for slots present in `config.moves`).
     - On `ChargeRelease`:
       - Select highest reached tier among `Charge3` (if present) -> `Charge2` -> `Charge1` -> `Normal1`, **or** if `state.chargeStep > 0` (from a chained `Tackle`), promote the minimum tier accordingly (`chargeStep == 1` -> at least `Charge2` if `chargeElapsed >= Charge1`, `chargeStep >= 2` -> `Charge3` if present and `chargeElapsed >= Charge1`).
       - Determine highest available charge slot `maxChargeMove` (`Charge3` if present else `Charge2`). If the released move has `overchargeSec > 0` and `chargeElapsed > chargeThreshold(config, maxChargeSlot) + move.overchargeSec`: set `lastReleaseOvercharged = true`, `lastChargeDamageMult = move.overchargeMult or 1.0`, emit `"ChargeOvercharged"`; otherwise `lastReleaseOvercharged = false`, `lastChargeDamageMult = 1.0`.
3. **Shoulder `Tackle` & Super-Armor**:
   - From `Charging`: `InputType == "Tackle"` (when `config.moves.Tackle ~= nil`) cancels charge (`"ChargeCancelled"`), enters `Attacking` with `activeMove = "Tackle"`, and increments `nextState.chargeStep = math.min(2, state.chargeStep + 1)`.
   - From `Idle`: `InputType == "Tackle"` (when `config.moves.Tackle ~= nil`) enters `Attacking` with `activeMove = "Tackle"`.
   - From `Attacking`: if `activeMove == "Tackle"` and `inputType == "ChargeStart"` at or after `comboWindowSec` (or buffered within `inputBufferWindowSec`), transitions directly into `Charging` **preserving `chargeStep`** so Greatsword players can `Charge -> Tackle -> Charge -> Tackle -> True Charged Slash (Charge3)`! Entering `Idle` resets `chargeStep = 0`.
   - During `Attacking`, compute `saStart = scaled(move.superArmorStartSec or 0, config)` and `saEnd = scaled(move.superArmorEndSec or 0, config)`: if `saEnd > saStart`, emit `"SuperArmorStart"` / `"SuperArmorEnd"` on boundary crossings and set `hasSuperArmor = newElapsed >= saStart and newElapsed < saEnd`, `superArmorDmgMult = if hasSuperArmor then (move.superArmorDmgMult or 1) else 1`.
4. **Synced Attack Movement (`moveStartSec..moveEndSec`)**:
   - Replace hardcoded `0..hitEnd` in `applyAttackSlice` with `moveStart = scaled(move.moveStartSec or 0, config)` and `moveEnd = scaled(move.moveEndSec or move.hitEndSec, config)`. When `moveStart == 0` and `moveEnd == hitEnd`, displacement math is bit-for-bit identical to existing behavior.

### 4.4 `BossCombatFSM.luau`, `DungeonTableLoader.luau` & `DungeonRuntimeDomain.luau` Extensions
1. **`BossCombatFSM.luau`**:
   - Add optional MHW fields to `BossPatternConfig` (`patternCategory`, `moveDist`, `moveStartSec`, `moveEndSec`, `trackStopSec`, `telegraphShape`, `hitboxRange`, `hitboxWidth`, `impactType`, `knockbackDist`, `launchHeight`, `downDurationSec`, `hitstopSec`, `cameraShakePreset`, `cooldownSec`, `minHpRatio`, `maxHpRatio`, `enrageWeightMult`, `requiredUnbrokenPart`).
   - Add `BossTuningOptions` (5th optional arg to `createInitial`) and fields on `BossState`: `stunDurationSec: number`, `knockdownDurationSec: number`, `enrageHpRatio: number`, `enrageSpeedMult: number`, `enrageDamageMult: number`, `headHitHeightStuds: number`, `isEnraged: boolean`, `facingLocked: boolean`, `movedDistInPattern: number`.
   - Add `triggeredEnrage: boolean` to `BossHitResult`. When `not bossKilled` and `not nextState.isEnraged` and `nextState.enrageHpRatio > 0` and `nextState.maxHp > 0` and `(nextState.hp / nextState.maxHp) <= nextState.enrageHpRatio`: set `nextState.isEnraged = true`, `triggeredEnrage = true`.
   - On Stun / Knockdown trigger, use `nextState.stunDurationSec` / `nextState.knockdownDurationSec` (default `3` / `3.5` when 4-arg `createInitial` is called).
   - Add `PatternSelectContext = { hpRatio: number?, isEnraged: boolean?, brokenParts: { [string]: boolean }?, cooldownUntil: { [number]: number }?, now: number? }` as optional 4th arg to `BossCombatFSM.choosePattern`:
     - Filter out patterns where:
       - `hpRatio < (pattern.minHpRatio or 0)` or `hpRatio > (pattern.maxHpRatio or 1)`
       - `pattern.requiredUnbrokenPart ~= nil and pattern.requiredUnbrokenPart ~= ""` and `brokenParts[pattern.requiredUnbrokenPart] == true`
       - `cooldownUntil[pattern.id] ~= nil and now < cooldownUntil[pattern.id]`
     - Effective weight = `pattern.weight * (if isEnraged then (pattern.enrageWeightMult or 1) else 1)`.
     - Fallback safely if filters empty the range pool (first relax range within valid non-broken/HP-valid pool; if still empty, fall back to base pool).
   - In `step(state, dt)`:
     - Scale pattern advancement by `speedMult = if state.isEnraged then state.enrageSpeedMult else 1` (status `Stunned`/`KnockedDown` durations do NOT shrink on enrage).
     - Emit `"TrackStop"` when crossing `trackStopSec` (`pattern.trackStopSec or pattern.telegraphSec`), setting `nextState.facingLocked = true`.
     - Update `movedDistInPattern` using exported `BossCombatFSM.computePatternMoveDelta(pattern, oldElapsed, newElapsed): number`.
2. **`DungeonTableLoader.luau`**:
   - Add `stunDurationSec`, `knockdownDurationSec`, `enrageHpRatio`, `enrageSpeedMult`, `enrageDamageMult`, `headHitHeightStuds` to `MonsterConfig` (safe defaults when omitted: `5.0`, `6.5`, `0`, `1.0`, `1.0`, `5.0`).
   - Parse all 19 optional MHW columns into `BossPatternConfig` (safe defaults from `docs/DATA_SCHEMA.md` §11 when omitted).
3. **`DungeonRuntimeDomain.luau`**:
   - Pass `MonsterConfig` MHW tuning options into `BossCombatFSM.createInitial` inside `freshBoss`.
   - Add `patternCooldownUntil: { [number]: number }` to `FloorRuntimeState` (cloned in `copyFloor`, cleared on `resetEncounterBoss` & boss respawn).
   - In `stepFloor`: build `PatternSelectContext` from `boss.hp / boss.maxHp`, `boss.isEnraged`, broken parts map, `nextFloor.patternCooldownUntil`, and `now`; pass to `BossCombatFSM.choosePattern`; when a pattern with `cooldownSec > 0` starts, record `nextFloor.patternCooldownUntil[pattern.id] = now + pattern.cooldownSec`.
   - On `BossHitStart` event: multiply damage by `if boss.isEnraged then boss.enrageDamageMult else 1`, and populate optional impact/feel metadata fields (`impactType`, `knockbackDist`, `launchHeight`, `downDurationSec`, `hitstopSec`, `cameraShakePreset`, `moveDist`) on `FloorStepEvent`.

### 4.5 `CombatSessionDomain.luau` Extensions
- Update `isSlot` to include `"Charge3"` and `"Tackle"`.
- Add optional `chargeDamageMult: number?` to `HitValidationInput` (default `1.0`; finite `> 0` clamped to `[0.1, 2.0]`, multiplied onto `move.motionValue` before `DamageRules.calculateHit`).
- Add optional/populated move feel fields on `HitValidationResult`: `hitstopSec: number`, `cameraShakePreset: string`, `impactType: string`, `knockbackDist: number`, `launchHeight: number` (`0`/`"None"`/`"Light"` on rejected hits).

## 5. Edge Cases to Verify
1. **Zero Regression on Legacy Callers**: All 283 existing tests (`BossCombatFSM.spec.luau`, `CombatActionFSM.spec.luau`, `CombatSessionDomain.spec.luau`, `DungeonTableLoader.spec.luau`, `DungeonRuntimeDomain.spec.luau`, `BossTimelines.spec.luau`, `Zone1EconomyBalance.spec.luau`, etc.) pass cleanly (with only the documented 32->34 / 8->10 slot count updates in `CombatTableLoader.spec.luau` and `CombatTimelines.spec.luau`).
2. **Getup Anti-Stunlock**: Taking a second boss `Launch` hit during `Getup` i-frames (`elapsed < 0.45s`) MUST be evaded (`evaded = true`, `appliedDamage = 0`).
3. **Tackle Super-Armor Clash**: `Greatsword` `Tackle` during `0.04s..0.40s` colliding with `AshWyvern` `LungingBite` (`Launch`, `22` knockback, `10` launch height) MUST resist `Launch`, take exactly `50%` boss damage, land `Tackle` stun damage on the boss, and allow immediate transition into `Charging` with `chargeStep` advanced toward `Charge3`.
4. **Overcharge & `Charge3`**: Releasing `Greatsword` at `2.05s` triggers `Charge3` with `lastReleaseOvercharged == false` and `lastChargeDamageMult == 1.0`; holding past `2.05 + 0.45 = 2.50s` triggers `Charge3` with `lastReleaseOvercharged == true` and `lastChargeDamageMult == 0.80`.
5. **Boss Enrage, Stun vs Knockdown & Broken-Part Pattern Skip**:
   - Dropping `AshWyvern` HP to `<= 40%` (`1800`) triggers `isEnraged = true`, `triggeredEnrage = true`, accelerates pattern playback by `1.15x`, and scales `BossHitStart.damage` by `1.20x`.
   - `AshWyvern` `Stunned` lasts `5.5s` while `KnockedDown` lasts `7.0s` (distinct durations, unaffected by enrage speed multiplier).
   - Breaking `Tail` causes `BossCombatFSM.choosePattern` (with `brokenParts.Tail = true`) to skip `TailSweep` cleanly without crashing.
6. **Excel Sync Integrity**: `python scripts/sync_tables.py --check` and `python scripts/sync_localization.py --check` exit `0`.

## 6. Acceptance Criteria (Automated Tests Only)
- [x] `WeaponMoveDataSheet.xlsx` (34 rows + 18 MHW cols), `BossPatternDataSheet.xlsx` (4 rows + 19 MHW cols), and `MonsterDataSheet.xlsx` (4 rows + 6 MHW cols) updated and synced via `scripts/sync-content.ps1 -TablesOnly`.
- [x] `CombatCcRules.luau` created and `CombatActionFSM`, `CombatTableLoader`, `BossCombatFSM`, `DungeonTableLoader`, `CombatSessionDomain`, `DungeonRuntimeDomain` updated with `--!strict` and zero Roblox globals.
- [x] `tests/unit/CombatCcRules.spec.luau` and `tests/sim/BossClashSim.spec.luau` pass all assertions.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`, zero regressions).
