# TASK-064: Remove Greatsword Tackle and Add Special Lifesteal

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: HackAndSlash

## 1. Goal (1-2 sentences)
Remove Greatsword Shoulder Tackle (`WeaponMoveDataSheet.Id = 10110`), including its `C` / mobile button and charge-skip chain, and make Special (`Q`) restore HP equal to `LifestealPct` of the damage that Special actually dealt.

## 2. Design (기획)

### 2.1 Tackle removal
- Delete sheet row `10110` (`Greatsword` / `Tackle`).
- Strip `Tackle` from every remaining `CancelToSlots` list.
- Hold LMB from Idle still starts charging after `HOLD_SEC`. Charge tiers come only from hold time (`Charge1` / `Charge2` / `Charge3`). There is no charge-step skip.
- PC `C` does nothing. Mobile touch pad drops the Tackle button and keeps Attack / Jump / Dodge / Skill1 / Skill2 / Special.
- Super-armor columns stay on the sheet for other future moves. `CombatCcRules` super-armor math stays; the Tackle action no longer opens a server armor window.

### 2.2 Special lifesteal
Workbook already has `LifestealPct`. Keep that column. Current Special rows use `0.1` (= 10%). Other moves stay `0`.

TASK-064 shipped heal from the swing's resolved damage, once per tick. **TASK-065 supersedes the damage basis:** heal uses actual HP lost, field AoE sums each monster, and overkill past remaining HP is ignored. The 10% rate, Special-only rule, tick cap, MaxHealth clamp, and popup stay.

```
hpLost = min(remainingHp, incomingDamage)
healRaw = sum(hpLost_i) * LifestealPct
```

Rules still in force from TASK-064:
1. Only `moveSlot == "Special"`.
2. Only an accepted, non-evaded hit.
3. `ConstDataSheet.LifestealMaxHealPctOfMaxHp` (`0.3`) caps one tick at `(MaxHealth * cap) / HitCount`.
4. Heal cannot raise HP above `MaxHealth`. Dead / missing Humanoid heals `0`.
5. `LifestealPct` missing, NaN, Inf, or `<= 0` → `0`. Values `> 1` clamp to `1`.
6. Server applies the heal. Local attacker sees `Combat.Lifesteal.Popup` (`+{amount} HP`) when heal `> 0`.
7. Training dummy has no HP pool, so dummy Special still uses resolved swing damage.

## 3. Scope & Files
### Create / Modify
- `docs/tasks/TASK-064.md`
- `src/ReplicatedStorage/Shared/Table/WeaponMoveDataSheet.xlsx`
- `src/ReplicatedStorage/Shared/Table/WeaponMoveDataSheet.txt` (via `scripts/sync-content.ps1`)
- `src/ReplicatedStorage/Shared/Config/CombatTableLoader.luau`
- `src/ReplicatedStorage/Shared/Rules/CombatActionFSM.luau`
- `src/ReplicatedStorage/Shared/Rules/CombatFeelRules.luau`
- `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau`
- `src/ServerScriptService/Server/Domain/CombatSessionDomain.luau`
- `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
- `tests/unit/CombatTableLoader.spec.luau`
- `tests/unit/CombatActionFSM.spec.luau`
- `tests/unit/CombatSessionDomain.spec.luau`
- `tests/unit/CombatFeelRules.spec.luau`
- `tests/unit/ResponsiveUiRules.spec.luau`
- `tests/sim/CombatTimelines.spec.luau`
- `tests/sim/BossClashSim.spec.luau`
- `tests/unit/AnimationContractRules.spec.luau` (weapon-row count only: `34` → `33`; clip catalog unchanged)

### Out of Scope (Do NOT touch)
- `docs/GDD.md`, `docs/DATA_SCHEMA.md`, `docs/ARCHITECTURE.md`, `docs/ASSET_SPEC.md`, `docs/UI_GUIDELINES.md`
- Animation assets / `PlayerGreatsword.model.json` / `AnimationContractRules` clip catalog
- `DungeonRuntimeAdapter.luau` hit broadcast protocol
- Gauge gain/spend (`TASK-063`), Skill1/Skill2 cooldowns, skill-tree math
- `ConstDataSheet` values already authored (`LifestealMaxHealPctOfMaxHp`)

## 4. Specification & Data Contracts

### 4.1 Sheet
- Remove `Id = 10110`.
- Keep `LifestealPct`. Special rows remain `0.1` unless the workbook already stores another finite value.
- Remaining Greatsword `CancelToSlots` must not contain `Tackle`.

### 4.2 Loader / move config
```luau
-- CombatActionFSM.MoveConfig
lifestealPct: number?, -- default 0; clamp to [0, 1]

-- CombatTableLoader.LoadedCombatData
lifestealMaxHealPctOfMaxHp: number, -- ConstDataSheet, default 0.3, clamp [0, 1]
```
`Tackle` is no longer a loaded `MoveSlot`. A leftover Tackle row is ignored.

### 4.3 Pure heal helper
```luau
-- Returns damage * clamp(lifestealPct, 0, 1) for a Special hit.
-- Non-Special, evaded, non-finite, or non-positive inputs return 0.
function CombatSessionDomain.computeSpecialLifesteal(
	moveSlot: string,
	damage: number,
	lifestealPct: number?,
	evaded: boolean?
): number
```
`HitValidationResult.lifestealHeal` stores this value from the resolved hit damage (`0` on reject / evade / non-Special).

### 4.4 Server adapter
After every accepted Dummy / Boss / Field / PVP hit:
1. `dealt = CheatRuntimeAdapter.resolveDealtDamage(...)`
2. `raw = CombatSessionDomain.computeSpecialLifesteal("Special", dealt, move.lifestealPct, evaded)`
3. `tickCap = MaxHealth * lifestealMaxHealPctOfMaxHp / max(1, HitCount)`
4. Apply `min(raw, tickCap, MaxHealth - Health)` to the attacker's Humanoid.
5. If applied heal `> 0`, `CombatHitBroadcast:FireClient(attacker, { event = "Lifesteal", attackerUserId, amount })`.

Remove `Tackle` from `RequestGate`, `onTackle`, and the `"Tackle"` combat action. Keep `getPlayerSuperArmor` as a no-op window lookup.

### 4.5 Client / HUD
- Remove `C` Tackle bind, `TouchTackle`, and Tackle visibility/text updates.
- Hold-to-charge from Idle only.
- On `event == "Lifesteal"` for the local attacker, popup `Combat.Lifesteal.Popup`.
- `computeMobileTouchButtons` returns 6 buttons; `MobileTouchButtonLayout` has no `tackle`.

### 4.6 FSM
- Drop `Tackle` from `MoveSlot` and `InputType`.
- Remove Tackle enter / cancel / buffer / charge-chain branches.
- `chargeStep` may remain on state but is no longer incremented.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] Loader: Greatsword has Charge3 and no Tackle; Special `lifestealPct == 0.1`; Normal1 `lifestealPct == 0`; const cap loads.
- [x] Domain: Special 100 damage at `0.1` heals `10`; evade / Normal1 / `0` pct / NaN heal `0`; result field matches helper.
- [x] FSM / timelines / BossClash: no Tackle move, Charge3 still reachable by hold, move-id count is 33.
- [x] Responsive UI: 6 touch buttons, no `tackle` rect, remaining buttons stay inside the pad with `>= 12px` gutters.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` then `scripts/verify.ps1` exits 0.
- [x] Zero Roblox engine globals inside `Shared/Rules/` and `Server/Domain/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-064.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` and `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 7. Result
- `sync-content.ps1` OK. `verify.ps1` PASS `490/490` (67 files).
- Removed Greatsword Tackle (`Id = 10110`), `C` / mobile Tackle button, and charge-step skip. Hold LMB still charges; Charge3 is hold-timed only.
- Special (`Q`) originally healed from the swing's resolved damage. TASK-065 changes the basis to actual HP lost, summed across field monsters, with overkill ignored. Special rows stay `0.1`. Tick cap is `ConstDataSheet.LifestealMaxHealPctOfMaxHp` (`0.3`) split by `HitCount`. Local popup uses `Combat.Lifesteal.Popup`.
- Workbook already had `LifestealPct`; that column was kept instead of adding a duplicate.
- `docs/GDD.md` / `docs/DATA_SCHEMA.md` still describe Tackle and do not yet list `LifestealPct` (logged in protocol §6.3).
