# TASK-067: Hybrid Hit-Confirm Skill Cancel at `HitEndSec` (`Skill1` Unconditional Exception)

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: BossAction / HackAndSlash

## 1. Goal (1-2 sentences)
Upgrade post-hit (`HitEndSec`) skill canceling from unconditional to a **Hybrid Hit-Confirm** rule: `Normal3`, Max-Charge (`Charge3`/`Charge2`), `Skill2`, and `Special` unlock immediate `HitEndSec` skill cancel **only when at least one hit connects** (0ms local predicted hit, preserving MHW whiff recovery risk), while `Skill1 (E)` remains an **unconditional gap-closer exception** so hunters can dash up to a mob pack and immediately chain into `R`/`Q`.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/CombatActionFSM.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
- `tests/unit/CombatActionFSM.spec.luau`

### Out of Scope (Do NOT touch)
- `CombatSessionDomain.luau`, `CombatRuntimeAdapter.luau`, `CombatTableLoader.luau`, `DungeonRuntimeAdapter.luau`.
- `WeaponMoveDataSheet.xlsx` / `.txt` (existing `CancelToSlots` columns already encode the exact cancel graph; no Excel edits needed).
- `Dodge` cancel timing (remains unconditional at `DodgeCancelSec` on every move).
- `Normal1` / `Normal2` (must stay unable to skill-cancel at `HitEndSec`, even on hit).
- `docs/GDD.md`, `docs/DATA_SCHEMA.md` (already updated).

## 3. Reference (Optional — KDS Reuse)
- Builds directly on `TASK-060` (`CombatActionFSM.luau` `HitEndSec` cancel) and `CombatController.client.luau`'s 0ms local predicted hit detection.

## 4. Specification & Data Contracts

### 4.1 Pure FSM Hit-Confirm State & Rule (`CombatActionFSM.luau`)
1. Add `hitConnectedInPhase: boolean` to `CombatState`:
   - Initialized to `false` in `createInitial`.
   - Preserved in `copyState`.
   - Explicitly reset to `false` in `enterIdle`, `enterAttack`, `enterDodge`, and `enterCharge` (a hit from one move MUST NEVER leak into the next move).
2. Export pure helper:
```luau
-- Marks that at least one hit connected during the active Attacking phase,
-- unlocking hit-confirmed HitEndSec skill cancels for this move only.
-- No-op (returns unchanged copy) when state.phase ~= "Attacking".
function CombatActionFSM.markHitConnected(state: CombatState): CombatState
```
3. Internal gate predicate:
```luau
local function skillCancelUnlocked(state: CombatState, activeSlot: MoveSlot): boolean
	return activeSlot == "Skill1" or state.hitConnectedInPhase == true
end
```
4. **Immediate Cancel & Input Buffering Semantics (`applyInput` & `bufferPlan`)**:
   - **Immediate execution** (`gateReached == true`, i.e., `force` or `state.phaseElapsed + EPS >= cancelAt`):
     - Require `skillCancelUnlocked(state, activeSlot)` in addition to `isSkillCancelInput(inputType)`, `canCancelTo(move, inputType)`, and `skillCancelReady(...)`.
     - If `hitConnectedInPhase == false` on a hit-confirmed move (`Normal3`, `Charge3`/`Charge2`, `Skill2`, `Special`), pressing `E`/`R`/`Q` after `HitEndSec` MUST NOT cancel early; it falls through to the normal `recoveryAt - window` buffer near `RecoveryEndSec`.
   - **Pre-`HitEndSec` Input Buffering** (`not force and state.phaseElapsed + EPS >= cancelAt - window and state.phaseElapsed + EPS < cancelAt`):
     - Still allow storing the skill input in `state.buffered` during `[cancelAt - window, cancelAt)` when `skillCancelReady(...)` is true, **even if `hitConnectedInPhase` is still `false` at press time** (because the blade sweep or late hit tick may connect before `HitEndSec`!).
   - **`bufferPlan` evaluation**:
     - Only schedule `return cancelAt, "cancel"` when `skillCancelUnlocked(state, activeSlot)` is `true`!
     - If the move whiffs (`hitConnectedInPhase` stays `false` through `HitEndSec`), `bufferPlan` does NOT fire at `cancelAt`; it falls through to `recoveryAt` (and the buffer naturally expires via `inputBufferWindowSec + BUFFER_GRACE_SEC` if `recoveryAt` is beyond the buffer lifetime).
     - If `markHitConnected(state)` is called **after** the player buffered a skill during `[HitEndSec - window, HitEndSec)` and **before** `HitEndSec`, `bufferPlan` on the next `step` sees `skillCancelUnlocked == true` and fires immediately right at `HitEndSec`!

### 4.2 Client 0ms Hit-Confirm Wiring (`CombatController.client.luau`)
1. Add a small local helper:
```luau
local function markLocalHitConnected(serial: number?)
	if serial ~= nil and serial ~= attackSerial then
		return
	end
	if fsmState.phase == "Attacking" and not fsmState.hitConnectedInPhase then
		fsmState = CombatActionFSM.markHitConnected(fsmState)
	end
end
```
2. Call `markLocalHitConnected(serial)` immediately at **0ms** (NEVER waiting on `CombatHitBroadcast` server RTT) on all 4 local predicted hit sites:
   - **Boss strike** (`emitBossStrike`, when a valid boss strike is dispatched).
   - **Field Mob cleave** (`resolveNonBossTargets`, inside `if not struckMob then` when at least one live field mob is inside `cleaveReach`).
   - **Lobby PvP target** (`resolveNonBossTargets`, inside `if nearest ~= nil then` when `HitPlayer` is fired).
   - **Training Dummy** (`resolveNonBossTargets`, when `withinReach(root.Position, dummy.Position)` fires `HitDummy`).
3. Do **NOT** call `markLocalHitConnected` on whiffed swings, and ensure `forceIdleCombat()` resets `fsmState.hitConnectedInPhase = false` alongside the other in-flight fields.

### 4.3 Edge Cases
- **Whiffed `Normal3` / `Charge3` / `Charge2` / `Skill2` / `Special`**: pressing `E`/`R`/`Q` at or after `HitEndSec` stays in `Attacking` until `RecoveryEndSec`; pressing `LeftShift` (`Dodge`) at `DodgeCancelSec` still cancels immediately.
- **Whiffed `Skill1` (Gap-Closer Exception)**: pressing `R`/`Q` at `HitEndSec` (or buffered within `window` before `HitEndSec`) cancels immediately even with `hitConnectedInPhase == false`.
- **Late Hit-Confirm with Early Buffer**: player presses `R` during `Normal3`'s hit window (`HitEndSec - 0.10s`) while `hitConnectedInPhase == false`, then `markHitConnected` fires `0.04s` later (still before `HitEndSec`) -> `step` fires `Skill2` right at `HitEndSec`.
- **Whiffed Early Buffer**: player presses `R` at `HitEndSec - 0.10s`, swing whiffs (`hitConnectedInPhase` stays `false`) -> `step` past `HitEndSec` MUST NOT cancel into `Skill2` at `HitEndSec`.
- **No Leak Across Chain**: `Normal3` hits -> cancels into `Skill2` -> `Skill2` starts with `hitConnectedInPhase == false`; if `Skill2` whiffs, `Skill2` MUST NOT cancel into `Special` at `HitEndSec`.
- **`Normal1` / `Normal2` on Hit**: calling `markHitConnected` during `Normal1` or `Normal2` still MUST NOT allow `E`/`R`/`Q` cancel at `HitEndSec`.
- **`markHitConnected` in `Idle`/`Charging`/`Dodging`**: returns unchanged copy with `hitConnectedInPhase == false` and does not mutate input.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `CombatActionFSM.spec.luau` covers:
  1. Whiffed `Normal3`, `Charge3` (Greatsword), `Charge2` (non-GS), `Skill2`, `Special` do NOT cancel at `HitEndSec`.
  2. Hit-confirmed (`markHitConnected`) `Normal3`, `Charge3`, `Charge2`, `Skill2`, `Special` DO cancel immediately at `HitEndSec`.
  3. `Skill1` cancels into `Skill2`/`Special` at `HitEndSec` unconditionally even without `markHitConnected`.
  4. Pre-`HitEndSec` buffered skill fires at `HitEndSec` if `markHitConnected` arrives before `HitEndSec`, and does NOT fire at `HitEndSec` on whiff.
  5. `hitConnectedInPhase` resets to `false` on transition into the next move (no leak across chain) and `Normal1`/`Normal2` remain blocked even when `hitConnectedInPhase == true`.
  6. `Dodge` still cancels unconditionally at `DodgeCancelSec` on whiff.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content check + all Lune tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-067.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 7. Implementation Result
- `CombatActionFSM.markHitConnected` plus `hitConnectedInPhase`. `Skill1` still cancels at `HitEndSec` on a whiff. `Normal3`, max charge, `Skill2`, and `Special` cancel there only after a hit. Early skill buffers wait for that confirm, and the flag resets on the next move. Dodge cancel is unchanged.
- Client calls `markLocalHitConnected` at the boss, field-mob, lobby, and dummy predicted-hit sites, and `forceIdleCombat` clears the flag.
- `verify.ps1`: `PASS 494/494 (67 files)`.
