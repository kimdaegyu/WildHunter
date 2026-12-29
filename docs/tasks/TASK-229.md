# TASK-229: Studio Damage Multiplier Cheat

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Infra

## 1. Goal (1-2 sentences)
Add a Studio-only F7 cheat that takes one multiplier and scales the damage the player deals by that factor. `1` restores normal damage.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/CheatRules.luau`
- `tests/unit/CheatRules.spec.luau`
- `src/ServerScriptService/Server/Adapters/CheatRuntimeAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/CheatController.client.luau`
- `src/localization/WildHunter.csv`
- `src/localization/WildHunter.rojo.csv` *(generated)*
- `src/ReplicatedStorage/Core/LocalizationKeys.luau` *(generated)*

### Out of Scope (Do NOT touch)
- Incoming damage, stun, knockdown, and part-break values.
- Existing cheat behavior, combat formulas, and DataStore schema.
- `docs/GDD.md`, `docs/ARCHITECTURE.md`, `docs/DATA_SCHEMA.md`, `docs/HANDOFF.md`.

## 3. Reference (Optional — KDS Reuse)
- None. Apply the multiplier inside `CheatRuntimeAdapter.resolveDealtDamage`, the same hook the zero-damage deal channel already uses.

## 4. Specification & Data Contracts
- **Inputs / Types**:
  ```luau
  export type CheatId = "ResetAccountData" | "ZeroDamage" | "SetGold" | "GrantBossCage" | "SetHunterLevel" | "DamageMult"
  export type DamageMultSpec = { mult: number }

  function CheatRules.parseDamageMult(param1: unknown, param2: unknown): (boolean, string?, DamageMultSpec?)
  function CheatRules.applyDamageMult(amount: number, mult: number?): number
  ```
- **Rules & Edge Cases**:
  1. Param 1 is the multiplier. Param 2 is ignored. Decimals are allowed.
  2. Empty, non-finite, below 1, above 10000, or over-length param 1 returns `InvalidParam`.
  3. Multiplier `1` restores normal dealt damage. The value lives in per-player memory only and is cleared when the player leaves.
  4. `resolveDealtDamage` multiplies first. If the zero-damage deal channel is on, the result stays 0.
  5. Taken damage is unchanged. Success code is `DamageMultSet` and includes `mult`.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] Unit test covers happy path + edge cases listed above.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-229.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
