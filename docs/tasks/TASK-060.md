# TASK-060: Pure Combat Core — HitEnd Skill-Cancel Matrix, Full-Charge Empower Buff & Field Kill-Reset

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: HackAndSlash

## 1. Goal (1-2 sentences)
Implement the pure-Luau combat rules backing WildHunter's Full-Combo loop: unconditional post-hit (`HitEndSec`) skill canceling (`Normal3`, Max-Charge, `Skill1`, `Skill2`, `Special`), data-driven Full-Charge Overdrive Buff (`FullChargeBuffMult`, `FullChargeBuffSec`, `FullChargeBuffVfx` from `WeaponDataSheet.txt`), wide field cleave target cap (`16`), and per-kill field skill cooldown reduction (`FieldKillSkillCooldownReduceSec`).

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Config/CombatTableLoader.luau`
- `src/ReplicatedStorage/Shared/Rules/CombatActionFSM.luau`
- `src/ServerScriptService/Server/Domain/CombatSessionDomain.luau`
- `tests/unit/CombatTableLoader.spec.luau`
- `tests/unit/CombatActionFSM.spec.luau`
- `tests/unit/CombatSessionDomain.spec.luau`

### Out of Scope (Do NOT touch)
- `CombatController.client.luau`, `CombatRuntimeAdapter.luau`, `VfxManager.luau`, `DungeonRuntimeAdapter.luau` (covered by `TASK-061`).
- `FieldMobDomain.luau` / `FieldMobController.client.luau` (`TASK-062`).
- Any `.xlsx` / `.txt` / `.csv` files (already updated and synced).

## 3. Reference (Optional — KDS Reuse)
- None; all data columns are already present in `WeaponDataSheet.txt`, `WeaponMoveDataSheet.txt`, and `ConstDataSheet.txt`.

## 4. Specification & Data Contracts

### 4.1 `CombatTableLoader.luau`
Extend exported types (keep backward-compatible defaults for legacy synthetic rows that omit the new columns):
```luau
export type WeaponStatsEntry = {
	id: number,
	weaponType: CombatActionFSM.WeaponType,
	nameKey: string,
	baseDamage: number,
	baseCriRate: number,
	gaugeMax: number,
	fullChargeBuffMult: number, -- from FullChargeBuffMult, default 1.0, clamped >= 1.0
	fullChargeBuffSec: number,  -- from FullChargeBuffSec, default 0, clamped >= 0
	fullChargeBuffVfx: string,  -- from FullChargeBuffVfx, trimmed string, default ""
}

export type LoadedCombatData = {
	weaponsByType: { [CombatActionFSM.WeaponType]: WeaponStatsEntry },
	configsByType: { [CombatActionFSM.WeaponType]: CombatActionFSM.CombatConfig },
	masteryDamagePctPerPoint: number,
	fieldKillSkillCooldownReduceSec: number, -- ConstDataSheet.FieldKillSkillCooldownReduceSec, default 0.5
	fieldMobHitstopSec: number,              -- ConstDataSheet.FieldMobHitstopSec, default 0.025
	fieldCleaveMaxTargetsWide: number,       -- ConstDataSheet.FieldCleaveMaxTargetsWide, default 16
}
```
Update `CombatTableLoader.cleaveSpecFor`:
```luau
function CombatTableLoader.cleaveSpecFor(
	weaponType: CombatActionFSM.WeaponType,
	moveSlot: CombatActionFSM.MoveSlot,
	wideMaxTargets: number?
): CleaveSpec
```
- Normal swings keep `maxTargets = 8`.
- When `wide == true` (`Special`, `Skill2`, Hammer `Charge2`, DualBlades `Skill1`), use `math.max(8, math.floor(wideMaxTargets or 16))` when finite, defaulting to `16`.

### 4.2 `CombatActionFSM.luau` — Unconditional `HitEndSec` Skill-Cancel & Helpers
1. **Unconditional Post-Hit Skill Cancel (`HitEndSec`)**:
   - During `state.phase == "Attacking"`, if `inputType` is `"Skill1"`, `"Skill2"`, or `"Special"`:
     - Check `canCancelTo(move, inputType)` (reading `move.cancelToSlots`, which in `WeaponMoveDataSheet.txt` enables:
       - `Normal3` -> `Skill1`, `Skill2`, `Special` *(NOT `Normal1` or `Normal2`!)*
       - Max-Charge (`Charge3` on Greatsword; `Charge2` on Hammer/DualBlades/Staff) -> `Skill1`, `Skill2`, `Special`
       - `Skill1` -> `Skill2`, `Special`
       - `Skill2` -> `Skill1`, `Special`
       - `Special` -> `Skill1`, `Skill2`).
     - Validate target move availability (exists in `config.moves`; cooldown ready for `Skill1`/`Skill2` at current/projected gate time; `state.combatGauge >= math.abs(targetMove.gaugeDelta)` for `Special`).
     - Cancel gate time is **`cancelAt = scaled(move.hitEndSec, config)`** (strictly after `HitStartSec..HitEndSec` finishes, regardless of whether a hit connected).
     - If `force or state.phaseElapsed + EPS >= cancelAt`: immediately transition via `enterAttack(state, targetSlot, facing, events)` (paying gauge for `Special` or setting cooldown for `Skill1`/`Skill2`, emitting `HitEnd` if still active and `MoveEnded` before `MoveStarted:<slot>`).
     - Else if `not force and state.phaseElapsed + EPS >= cancelAt - window`: store in `state.buffered`!
   - Update `bufferPlan` so a buffered `"Skill1"` / `"Skill2"` / `"Special"` that passes `canCancelTo(move, buffered.inputType)` fires at `cancelAt = scaled(move.hitEndSec, config)` (when `cancelAt < recoveryAt - EPS`) with action `"cancel"`!
   - Preserve exact existing behavior for `Normal1`/`Normal2` (no `Skill1`/`Skill2`/`Special` in `cancelToSlots`, so they still wait for `recoveryEndSec` or `recoveryAt - window` buffer), `Dodge`, and `Tackle`.
2. **New Pure Helpers**:
```luau
-- Returns true if slot is the highest charge move configured for this weapon
-- ("Charge3" when config.moves.Charge3 ~= nil, else "Charge2").
function CombatActionFSM.isMaxChargeSlot(config: CombatConfig, slot: MoveSlot): boolean

-- Shaves reduceSec off remaining skill1CooldownEnd and skill2CooldownEnd, clamping >= state.now.
-- Non-finite or <= 0 reduceSec returns an unchanged copy.
function CombatActionFSM.reduceSkillCooldowns(state: CombatState, reduceSec: number): CombatState
```

### 4.3 `CombatSessionDomain.luau` — Authoritative Full-Charge Buff & Field Kill Cooldown Reduction
1. Extend `CombatantState` (default initialized cleanly in `createInitialState` and `copyState`):
```luau
	fullChargeBuffUntil: number, -- 0 when inactive
	fullChargeBuffMult: number,  -- 1 when inactive
	fullChargeBuffVfx: string,   -- "" when inactive
```
2. Extend `HitValidationResult` (and `reject` default values):
```luau
	fullChargeBuffTriggered: boolean, -- true when THIS hit activated/refreshed the full-charge buff
	fullChargeBuffApplied: boolean,   -- true when THIS hit's damage was multiplied by an active buff
	fullChargeBuffMult: number,       -- active multiplier after resolving this hit (1 when inactive)
	fullChargeBuffUntil: number,      -- expiry timestamp after resolving this hit (0 when inactive)
	fullChargeBuffVfx: string,        -- active VFX name after resolving this hit ("" when inactive)
	isOverdriveFinish: boolean,       -- true when moveSlot == "Special" and fullChargeBuffApplied == true
```
3. **Exact Buff Resolution Rules inside `validateAndResolveHit`**:
   - Determine `isMaxCharge = CombatActionFSM.isMaxChargeSlot(config, input.moveSlot)`.
   - Determine whether an existing buff is active right now:
     `buffActive = (not isMaxCharge) and state.fullChargeBuffUntil > input.now and state.fullChargeBuffMult > 1`.
   - **Application**: If `buffActive` (and hit is accepted & not evaded), multiply `damage` by `state.fullChargeBuffMult` (e.g. `1.5x`) and set `fullChargeBuffApplied = true`. If `input.moveSlot == "Special"`, also set `isOverdriveFinish = true`.
   - **Trigger / Refresh**: If `isMaxCharge` (and hit is accepted & not evaded) and `weapon.fullChargeBuffSec > 0 and weapon.fullChargeBuffMult > 1`:
     - Set `nextState.fullChargeBuffUntil = input.now + weapon.fullChargeBuffSec`
     - Set `nextState.fullChargeBuffMult = weapon.fullChargeBuffMult`
     - Set `nextState.fullChargeBuffVfx = weapon.fullChargeBuffVfx`
     - Set `fullChargeBuffTriggered = true`
     - *(The max-charge hit itself does NOT multiply itself by `fullChargeBuffMult`.)*
   - **Expiry Cleanup**: If not newly triggered and `nextState.fullChargeBuffUntil <= input.now`, reset `nextState.fullChargeBuffUntil = 0`, `nextState.fullChargeBuffMult = 1`, `nextState.fullChargeBuffVfx = ""`.
   - **Weapon Switch**: `switchWeapon` clears `fullChargeBuffUntil = 0`, `fullChargeBuffMult = 1`, `fullChargeBuffVfx = ""`.
4. **New Pure Helper for Field Mob Kill-Reset**:
```luau
-- Reduces skill1CooldownEnd and skill2CooldownEnd by killCount * reducePerKillSec, clamped >= now.
-- Ignores NaN / Inf / <= 0 inputs and never mutates state.
function CombatSessionDomain.applyFieldKillCooldownReduce(
	state: CombatantState,
	now: number,
	killCount: number,
	reducePerKillSec: number
): CombatantState
```

### 4.4 Edge Cases
- `Normal1` / `Normal2` pressed with `E`/`R`/`Q` at `HitEndSec` MUST NOT cancel early (must wait until `RecoveryEndSec` / normal recovery buffer).
- `Normal3`, `Charge3` (GS), `Charge2` (Hammer/DualBlades/Staff), `Skill1`, `Skill2`, `Special` MUST cancel cleanly right at `HitEndSec` (and via input buffer within `inputBufferWindowSec` before `HitEndSec`) into their allowed `CancelToSlots` targets.
- Attempting to cancel `Skill1 -> Skill1` or `Special -> Special` MUST be rejected (not in `CancelToSlots`, and cooldown/gauge enforced).
- `Special` cancel with insufficient gauge (`< 100`) MUST NOT cancel the active animation.
- Evaded max-charge hit (`targetHasIFrame == true`) MUST NOT trigger the Full-Charge buff.
- Buff expires cleanly at `now >= fullChargeBuffUntil`; re-landing a max-charge hit refreshes `fullChargeBuffUntil = now + fullChargeBuffSec`.
- `NaN` / `Inf` / negative values in `killCount` or `reducePerKillSec` are safely ignored.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `CombatTableLoader.spec.luau` verifies `FullChargeBuffMult`, `FullChargeBuffSec`, `FullChargeBuffVfx`, `fieldKillSkillCooldownReduceSec`, `fieldMobHitstopSec`, `fieldCleaveMaxTargetsWide`, and wide `cleaveSpecFor` (`16` vs `8`).
- [x] `CombatActionFSM.spec.luau` verifies full cancel matrix (`Normal3`, max-charge, `Skill1 <-> Skill2 <-> Special`, blocked on `Normal1`/`Normal2`, blocked on insufficient gauge/cooldown, buffered before `HitEndSec`, and `reduceSkillCooldowns`).
- [x] `CombatSessionDomain.spec.luau` verifies Full-Charge buff activation (no self-multiply), `1.5x` follow-up damage, `isOverdriveFinish` on `Special`, expiry, weapon-switch reset, evaded-hit no-trigger, and `applyFieldKillCooldownReduce`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.
- [x] Zero Roblox engine globals inside `Shared/Config/`, `Shared/Rules/`, or `Server/Domain/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-060.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 7. Result
- `verify.ps1` PASS `482/482` (67 files).
- `Normal3`, max-charge, `Skill1`, `Skill2`, and `Special` cancel into allowed skills at `HitEndSec`; `Normal1`/`Normal2` still wait for recovery.
- Full-charge hits start the weapon overdrive buff without multiplying themselves; later hits use the buff, and field kills can shave Skill1/Skill2 cooldowns.
- Changed files: `CombatTableLoader.luau`, `CombatActionFSM.luau`, `CombatSessionDomain.luau`, and the three matching spec files.
