# TASK-002: M2 Combat Action Core (4-Weapon Combo/Charge FSM, Attack Movement, Input Buffer, Soft Aim & Skill Tree)

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Status**: DONE
- **Pillar**: HackAndSlash / BossAction (Milestone M2)

## 1. Goal
Implement the 100% pure-Luau combat action engine for WildHunter's 4 weapon classes (`Greatsword`, `Hammer`, `DualBlades`, `Staff`), supporting all 9 core action feel rules from `docs/GDD.md`:
1. Skill Tree node upgrades & stat modifiers (attack speed, charge time reduction, damage, dodge cooldown reduction, crit rate, gauge gain).
2. Soft Aim Assist on the XZ plane (`SoftAimRules`).
3. Deterministic `CombatActionFSM`: Normal 3-hit combo, Charge 1/2 + Charge Cancel, Dodge roll (i-frames & cooldown), Combat Gauge + Special (`Q`), Active Skills 1/2 (`E`/`R`), Input Buffering, Per-Combo Direction Change, Direction Lock & Free Movement Restriction during attacks, and Attack Movement displacement.

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Rules/SkillTreeRules.luau`
- `src/ReplicatedStorage/Shared/Rules/SoftAimRules.luau`
- `src/ReplicatedStorage/Shared/Rules/CombatActionFSM.luau`
- `tests/unit/SkillTreeRules.spec.luau`
- `tests/unit/SoftAimRules.spec.luau`
- `tests/unit/CombatActionFSM.spec.luau`
- `tests/sim/CombatTimelines.spec.luau`

### Out of Scope (Do NOT touch)
- Roblox Adapters, Humanoid/Animator/RemoteEvents, Client HUD, VFX, Equipment/Crafting (M3), Dungeons/Boss FSM (M4).
- Do NOT edit `.xlsx` files or `scripts/sync_*.py`.
- Do NOT modify `TASK-001` modules (`BigNumberRules`, `PenIdleRules`, `MasteryRules`, `DataConfig`).

## 3. Reference & Important Rule
- **Roblox + Lune Dual Sibling Import Rule** (see `.cursor/rules/luau-standards.mdc`):
  ```luau
  local loadModule = require :: any
  local SoftAimRules = if script then require((script.Parent :: any).SoftAimRules) else loadModule("./SoftAimRules")
  ```
- Seeded M2 serialized tables under `src/ReplicatedStorage/Shared/Table/`:
  - `WeaponDataSheet.txt` (4 starter weapons: `1001..1004`)
  - `WeaponMoveDataSheet.txt` (32 moves: 4 weapons × `Normal1..3`, `Charge1..2`, `Special`, `Skill1`, `Skill2`)
  - `SkillTreeDataSheet.txt` (10 nodes: universal + per-weapon)
  - `ConstDataSheet.txt` (includes `InputBufferWindowSec=0.2`, `SoftAimMaxAngleDeg=30`, `SoftAimMaxDist=18`, `BaseDodgeCooldownSec=1.2`, `DodgeIFrameStartSec=0.05`, `DodgeIFrameEndSec=0.32`, `DodgeDurationSec=0.45`, `DodgeMoveDist=11`)
- CSV loader for `tests/sim/`: `src/ReplicatedStorage/Core/CsvParser.luau`.

## 4. Specification & Data Contracts

### 4.1 `SkillTreeRules.luau`
```luau
export type WeaponType = "Greatsword" | "Hammer" | "DualBlades" | "Staff"
export type ScopeType = "All" | WeaponType
export type StatType =
	"AttackSpeedPct"
	| "ChargeTimeReducePct"
	| "DamagePct"
	| "DodgeCooldownReducePct"
	| "CriRateAdd"
	| "GaugeGainPct"

export type SkillNodeConfig = {
	id: number,
	weaponType: ScopeType,
	statType: StatType,
	valuePerRank: number,
	maxRank: number,
	prereqNodeId: number, -- 0 = root
	costType: "Gold" | "SkillPoint",
	baseCost: number,
	costGrowth: number,
}

export type SkillTreeState = {
	skillPoints: number,
	gold: number,
	ranks: { [number]: number }, -- nodeId -> rank
}

export type CombatModifiers = {
	attackSpeedMult: number, -- 1 + AttackSpeedPct (clamped >= 0.5)
	chargeTimeMult: number, -- 1 - ChargeTimeReducePct (clamped >= 0.25)
	damageMult: number, -- 1 + DamagePct
	dodgeCooldownMult: number, -- 1 - DodgeCooldownReducePct (clamped >= 0.30)
	criRateAdd: number,
	gaugeGainMult: number, -- 1 + GaugeGainPct
}
```
Required pure functions (return new state without mutating caller tables):
1. `SkillTreeRules.getUpgradeCost(node: SkillNodeConfig, currentRank: number): number` -> `math.floor(node.baseCost * (node.costGrowth ^ currentRank) + 0.5)` (minimum `1` if `baseCost > 0`).
2. `SkillTreeRules.canUpgrade(state: SkillTreeState, nodes: { [number]: SkillNodeConfig }, nodeId: number): (boolean, string?)`
   - Reject `"UnknownNode"`, `"MaxRank"`, `"MissingPrerequisite"` (when `prereqNodeId > 0` and `(state.ranks[prereqNodeId] or 0) < 1`), `"InsufficientSkillPoints"`, or `"InsufficientGold"`.
3. `SkillTreeRules.upgrade(state: SkillTreeState, nodes: { [number]: SkillNodeConfig }, nodeId: number): (boolean, SkillTreeState | string)`
4. `SkillTreeRules.computeModifiers(ranks: { [number]: number }, nodes: { [number]: SkillNodeConfig }, weaponType: WeaponType): CombatModifiers`
   - Sums only nodes where `node.weaponType == "All" or node.weaponType == weaponType`.

### 4.2 `SoftAimRules.luau`
```luau
export type Vec2 = { x: number, z: number }

export type AimTarget = {
	id: string,
	pos: Vec2,
	alive: boolean?,
}

export type AimResult = {
	dir: Vec2, -- unit vector on XZ plane
	targetId: string?, -- nil if no target assisted
	assisted: boolean,
}

SoftAimRules.normalize(v: Vec2, fallback: Vec2?): Vec2
SoftAimRules.resolveAim(
	origin: Vec2,
	desiredDir: Vec2,
	targets: { AimTarget },
	maxAngleDeg: number,
	maxDist: number,
	assistStrength: number? -- default 0.65, clamped 0..1
): AimResult
```
- Ignore targets with `alive == false`, distance `<= 0` or `> maxDist`, or angle from `desiredDir` `> maxAngleDeg`.
- Pick the best candidate inside the cone (lowest angular offset, breaking ties by shortest distance).
- Blend normalized `desiredDir` toward `dirToTarget` by `assistStrength` and re-normalize so the assist feels helpful without snapping awkwardly 100%.

### 4.3 `CombatActionFSM.luau`
```luau
export type WeaponType = "Greatsword" | "Hammer" | "DualBlades" | "Staff"
export type MoveSlot = "Normal1" | "Normal2" | "Normal3" | "Charge1" | "Charge2" | "Special" | "Skill1" | "Skill2"
export type Phase = "Idle" | "Charging" | "Attacking" | "Dodging"
export type InputType =
	"NormalAttack"
	| "ChargeStart"
	| "ChargeRelease"
	| "ChargeCancel"
	| "Dodge"
	| "Special"
	| "Skill1"
	| "Skill2"

export type MoveConfig = {
	id: number,
	weaponType: WeaponType,
	moveSlot: MoveSlot,
	motionValue: number,
	stunDamage: number,
	knockdownDamage: number,
	partBreakMult: number,
	gaugeDelta: number,
	chargeSec: number,
	cooldownSec: number,
	attackMoveDist: number,
	hitStartSec: number,
	hitEndSec: number,
	comboWindowSec: number, -- 0 means terminal move (no combo follow-up)
	dodgeCancelSec: number,
	recoveryEndSec: number,
	animClipName: string,
}

export type CombatConfig = {
	weaponType: WeaponType,
	gaugeMax: number,
	moves: { [MoveSlot]: MoveConfig },
	modifiers: SkillTreeRules.CombatModifiers,
	inputBufferWindowSec: number, -- 0.20
	baseDodgeCooldownSec: number, -- 1.20
	dodgeIFrameStartSec: number, -- 0.05
	dodgeIFrameEndSec: number, -- 0.32
	dodgeDurationSec: number, -- 0.45
	dodgeMoveDist: number, -- 11.0
}

export type BufferedInput = {
	inputType: InputType,
	desiredDir: SoftAimRules.Vec2,
	bufferedAt: number,
}

export type CombatState = {
	phase: Phase,
	now: number,
	facing: SoftAimRules.Vec2,
	activeMove: MoveSlot?,
	phaseElapsed: number,
	chargeElapsed: number,
	combatGauge: number,
	dodgeCooldownEnd: number,
	skill1CooldownEnd: number,
	skill2CooldownEnd: number,
	buffered: BufferedInput?,
	hitActive: boolean,
	hasIFrame: boolean,
	movedDistInPhase: number,
}

export type StepResult = {
	state: CombatState,
	displacement: SoftAimRules.Vec2, -- Attack Movement / Dodge Movement delta for this step
	canFreeMove: boolean, -- true ONLY in "Idle" (false in Attacking, Dodging, Charging)
	directionLocked: boolean, -- true in Attacking & Dodging
	hitActive: boolean,
	hasIFrame: boolean,
	events: { string }, -- e.g. "MoveStarted:Normal1", "HitStart", "HitEnd", "MoveEnded", "DodgeStarted", "ChargeCancelled"
}
```
Required pure functions (immutable — return new state):
1. `CombatActionFSM.createInitial(initialFacing: SoftAimRules.Vec2?, startTime: number?): CombatState`
2. `CombatActionFSM.submitInput(state, config, inputType, desiredDir, targets?, aimConfig?): (CombatState, { string })`
   - **Timing scaling**: For any move, effective timestamps scale by `1 / config.modifiers.attackSpeedMult`; charge thresholds (`Charge1.chargeSec`, `Charge2.chargeSec`) scale by `config.modifiers.chargeTimeMult`; dodge cooldown scales by `config.modifiers.dodgeCooldownMult`.
   - **From `"Idle"`**:
     - `"NormalAttack"` -> start `Normal1` (applies Soft Aim if `targets` provided; locks `facing`).
     - `"ChargeStart"` -> enter `"Charging"` (`chargeElapsed = 0`).
     - `"Dodge"` -> if `now >= dodgeCooldownEnd`, start `"Dodging"`, set `dodgeCooldownEnd = now + baseDodgeCooldownSec * dodgeCooldownMult`, lock `facing` to `desiredDir`.
     - `"Special"` -> requires `combatGauge >= math.abs(Special.gaugeDelta)` (and `Special.gaugeDelta < 0`); deducts gauge, starts `Special`.
     - `"Skill1"` / `"Skill2"` -> requires `now >= skillCooldownEnd`; sets cooldown `now + move.cooldownSec`, starts move.
   - **From `"Charging"`**:
     - `"ChargeCancel"` -> immediately return to `"Idle"` (`events = { "ChargeCancelled" }`), no recovery delay.
     - `"Dodge"` -> immediately cancels charge AND starts `"Dodging"` (if off cooldown; emits `"ChargeCancelled"` + `"DodgeStarted"`).
     - `"ChargeRelease"` -> if `chargeElapsed >= effCharge2` start `Charge2`, elseif `chargeElapsed >= effCharge1` start `Charge1`, else fall back to `Normal1`! Facing updates to `desiredDir` (+ Soft Aim) on release and locks during swing.
   - **From `"Attacking"`**:
     - **Direction Lock**: Never changes `facing` mid-swing.
     - **Combo Transition**: If `inputType == "NormalAttack"` and active move is `Normal1` (next `Normal2`) or `Normal2` (next `Normal3`) and `comboWindowSec > 0`:
       - If `phaseElapsed >= effComboWindow`, immediately transition to next combo step AND **allow direction change** to `desiredDir` (+ Soft Aim)!
       - Else if `phaseElapsed >= effComboWindow - config.inputBufferWindowSec`, store in `state.buffered`.
     - **Dodge Cancel**: If `inputType == "Dodge"` and `now >= dodgeCooldownEnd`:
       - If `phaseElapsed >= effDodgeCancel`, immediately cancel recovery into `"Dodging"` with new `desiredDir`!
       - Else if `phaseElapsed >= effDodgeCancel - config.inputBufferWindowSec`, store in `state.buffered`.
     - **Other Inputs near Recovery End**: If `phaseElapsed >= effRecoveryEnd - config.inputBufferWindowSec`, buffer `"NormalAttack"`, `"Special"`, `"Skill1"`, `"Skill2"`, or `"Dodge"`.
3. `CombatActionFSM.step(state, config, dt: number, targets?, aimConfig?): StepResult`
   - Advances `now += dt` and `phaseElapsed += dt` (or `chargeElapsed += dt` while `"Charging"`).
   - Computes **Attack Movement / Dodge Movement**:
     - During `"Attacking"`, distribute `move.attackMoveDist` smoothly from `t = 0` to `effHitEnd` (clamping so total moved distance in the phase equals `move.attackMoveDist` regardless of `dt` step size!).
     - During `"Dodging"`, distribute `config.dodgeMoveDist` linearly from `t = 0` to `config.dodgeDurationSec`.
     - Displacement is `facing * stepDeltaDist`.
   - Updates `hitActive` (`phase == "Attacking" and phaseElapsed >= effHitStart and phaseElapsed < effHitEnd`) and `hasIFrame` (`phase == "Dodging" and phaseElapsed >= dodgeIFrameStartSec and phaseElapsed < dodgeIFrameEndSec`), emitting `"HitStart"` / `"HitEnd"` on transitions.
   - Consumes valid `state.buffered` input automatically as soon as its gate (`effComboWindow`, `effDodgeCancel`, or `effRecoveryEnd`) is reached (discarding expired buffers older than `config.inputBufferWindowSec + 0.05`).
   - Transitions `"Attacking"` -> `"Idle"` at `effRecoveryEnd` and `"Dodging"` -> `"Idle"` at `dodgeDurationSec`.
4. `CombatActionFSM.applyGaugeOnHit(state: CombatState, config: CombatConfig, moveSlot: MoveSlot): CombatState`
   - If `move.gaugeDelta > 0`, adds `move.gaugeDelta * config.modifiers.gaugeGainMult` clamped to `[0, config.gaugeMax]`.

## 5. Edge Cases to Cover in Tests
1. `SkillTreeRules`: Prerequisite enforcement (cannot buy `QuickCharge` id 3 before `SwiftHands` id 2), weapon-scope filtering (`GreatswordFocus` does not buff `Staff`), lower clamps (`chargeTimeMult >= 0.25`, `dodgeCooldownMult >= 0.30`).
2. `SoftAimRules`: Target outside cone (`> 30°`) or outside range (`> 18` studs) or `alive = false` is ignored; closer/centered target inside cone gently pulls aim vector.
3. `CombatActionFSM`:
   - `Normal1 -> Normal2 -> Normal3` combo chain with direction locked mid-swing AND direction changed cleanly at each combo transition.
   - `canFreeMove == false` during `"Attacking"` and `"Dodging"`, `true` in `"Idle"`.
   - Total Attack Movement displacement summed over small `dt` steps (`0.016s`) equals exact `move.attackMoveDist` (within `1e-4`).
   - Input buffering pressed `0.10s` before `ComboWindow` auto-chains `Normal2` on the exact window open; input pressed too early (`0.40s` before) does NOT buffer.
   - `Charge1` vs `Charge2` release thresholds, short tap fallback to `Normal1`, `ChargeCancel` instant return to `Idle`, and `Dodge` during charge cancelling directly into dodge i-frames.
   - `Special` fails when gauge `< 100`, succeeds and consumes `100` when full; `Skill1`/`Skill2` cooldown enforcement.
4. `tests/sim/CombatTimelines.spec.luau`:
   - Reads real `WeaponDataSheet.txt`, `WeaponMoveDataSheet.txt`, `SkillTreeDataSheet.txt`, `ConstDataSheet.txt` via `CsvParser`.
   - Asserts all 4 weapons have all 8 `MoveSlot` rows (32 total) with valid monotonic timings (`0 <= HitStart < HitEnd <= RecoveryEnd`, `DodgeCancel <= RecoveryEnd`) and non-empty `AnimClipName`.
   - Simulates a full 3-hit combo + Charge2 + Special rotation for each of the 4 weapons and verifies expected weapon identity (`Hammer` highest Stun, `Greatsword` highest single-hit Charge2 MotionValue, `DualBlades` fastest 3-hit combo time).

## 6. Acceptance Criteria (Automated Tests Only)
- [x] All 3 pure rule modules implemented with `--!strict`, Roblox+Lune dual sibling require, and zero Roblox engine globals.
- [x] Unit tests + `tests/sim/CombatTimelines.spec.luau` pass deterministically.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
