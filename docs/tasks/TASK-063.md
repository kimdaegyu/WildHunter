# TASK-063: Combat Gauge — Gain on Hit Only, Spend on Special Use (Server-Authoritative)

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: HackAndSlash

## 1. Goal (1-2 sentences)
**Rule: the Combat Gauge fills only when an attack connects, and is spent the moment a Special (`Q`) is used (hit or whiff).** Today the client predicts a gain when the hit window opens (`CombatController.client.luau` `onHitWindow` -> `applyGaugeOnHit`), so whiffed swings fill the HUD bar, while the server only gains on validated hits and only spends the Special's cost on its first validated hit (a whiffed `Q` is never charged server-side). Make the server the single source of truth for both gain and spend and mirror it to the client.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/CombatActionFSM.luau`
- `src/ServerScriptService/Server/Domain/CombatSessionDomain.luau`
- `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
- `tests/unit/CombatActionFSM.spec.luau`
- `tests/unit/CombatSessionDomain.spec.luau`

### Out of Scope (Do NOT touch)
- `.xlsx` `GaugeDelta` values, `GaugeGainPct` skill-tree math, gain amount formula in `validateAndResolveHit`.
- Skill1/Skill2 cooldown start timing (still started on first validated hit server-side; separate concern).
- `DungeonRuntimeAdapter.luau` / `FieldMobDomain.luau`, HUD layout, localization, VFX.

## 3. Specification & Data Contracts

### 3.1 Pure FSM helper (`CombatActionFSM.luau`)
```luau
-- Returns a copy of state with combatGauge = serverGauge clamped to [0, config.gaugeMax].
-- Non-finite serverGauge returns an unchanged copy. Never mutates the input.
function CombatActionFSM.syncGaugeFromServer(state: CombatState, config: CombatConfig, serverGauge: number): CombatState
```
`CombatActionFSM.applyGaugeOnHit` stays exported but the client must stop calling it from the swing path.

### 3.2 Server domain (`CombatSessionDomain.luau`)
1. Add `specialPaidSerial: number` to `CombatantState` (default `-1` in `createState`, preserved by `copyState`, reset to `-1` on weapon switch / death reset).
2. New function:
```luau
export type SpecialStartResult = { accepted: boolean, reason: string?, nextState: CombatantState }

-- Charges the Special cost at the moment of use. Rejects with "InsufficientGauge" when
-- state.combatGauge < |move.gaugeDelta|, "InvalidMove" when the weapon has no Special, and
-- "InvalidHitTick" for non-finite attackSerial. On success: combatGauge -= cost (floor 0),
-- specialPaidSerial = attackSerial. Re-sending the same attackSerial is a no-op accept
-- (never double charges).
function CombatSessionDomain.startSpecial(
	state: CombatantState,
	data: CombatTableLoader.LoadedCombatData,
	attackSerial: number
): SpecialStartResult
```
3. In `validateAndResolveHit`, for `moveSlot == "Special"`:
   - If `useTicks and state.specialPaidSerial == attackSerial`: the cost is **already paid** -> skip the `InsufficientGauge` check and skip the on-hit deduction (gauge must not drop twice).
   - Otherwise (legacy/no prior start, e.g. old clients or tests) keep current behavior: check gauge and deduct on the first validated hit.
4. Gauge **gain** logic is unchanged (first validated, non-evaded tick of an attack serial only).

### 3.3 Server adapter (`CombatRuntimeAdapter.luau`)
- New combat action `"SpecialStart"` with payload `{ attackSerial: number }`: gate with `RequestGate` (`SpecialStart = 0.25`), require `canPlayerAct`, call `CombatSessionDomain.startSpecial`, store `nextState` when accepted. Always call `syncBuffAttributes` afterwards (also when rejected, so the client snaps back).
- `syncBuffAttributes(player, state, nowOs)` additionally publishes `player:SetAttribute("CombatGauge", state.combatGauge)` (finite, `>= 0`; `0` when `state == nil`).

### 3.4 Client (`CombatController.client.luau`)
1. Remove `fsmState = CombatActionFSM.applyGaugeOnHit(fsmState, config, slot)` from `onHitWindow`. Swinging never raises the gauge locally.
2. On the FSM event `MoveStarted:Special` (after `attackSerial` is incremented for that activation) call `fireAction("SpecialStart", { attackSerial = attackSerial })`. The FSM keeps deducting locally so the HUD drops instantly.
3. Keep `serverGauge` from `player:GetAttributeChangedSignal("CombatGauge")` (tracked in `connections`; also read at startup, `CharacterAdded`, `switchWeapon`) and apply `fsmState = CombatActionFSM.syncGaugeFromServer(fsmState, config, serverGauge)` on every change.
4. **Grace window**: for `0.5s` after sending `SpecialStart`, ignore server updates that would *raise* the local gauge (stale pre-deduction value in flight); a lower value or the end of the window re-syncs normally. NaN/Inf attribute values are ignored.

## 4. Acceptance Criteria (Automated Tests Only)
- [x] `CombatActionFSM.spec.luau`: `syncGaugeFromServer` clamps to `[0, gaugeMax]`, ignores NaN/Inf, never mutates input, leaves other fields untouched.
- [x] `CombatSessionDomain.spec.luau`:
  - `startSpecial` with enough gauge deducts the cost once, sets `specialPaidSerial`; repeated same serial does not charge again; insufficient gauge rejects with `InsufficientGauge` and leaves state unchanged; non-finite serial rejects.
  - After `startSpecial`, the following Special hit tick with the same serial is accepted without a second deduction and even when remaining gauge `< cost`; a hit with a different serial and gauge `< cost` is rejected.
  - A whiffed Special (`startSpecial` only, no hit) leaves the gauge spent.
  - A non-Special hit gains gauge only on the first validated non-evaded tick (existing behavior regression).
  - Legacy path (Special hit without `startSpecial`) still deducts on first hit.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.
- [x] Zero Roblox engine globals inside `Shared/Rules/` and `Server/Domain/`.

## 5. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-063.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 6. Result
- `verify.ps1` PASS `489/489` (67 files).
- Combat Gauge now fills only on validated hits; Special (`Q`) spends on use via server `SpecialStart`, including whiffs.
- Client HUD still drops instantly from the FSM, then mirrors `CombatGauge` with a 0.5s grace against stale pre-spend values.
- Changed files: `CombatActionFSM.luau`, `CombatSessionDomain.luau`, `CombatRuntimeAdapter.luau`, `CombatController.client.luau`, `CombatActionFSM.spec.luau`, `CombatSessionDomain.spec.luau`.
