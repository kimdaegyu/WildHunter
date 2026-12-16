# TASK-088: Studio Set Gold Cheat

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Infra

## 1. Goal (1-2 sentences)
Add a third Studio-only cheat, `SetGold`, to the existing F7 cheat panel so a developer can replace the current gold or add to it without wiping the account.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/CheatRules.luau`
- `tests/unit/CheatRules.spec.luau`
- `src/ServerScriptService/Server/Domain/IdleSessionDomain.luau`
- `tests/unit/IdleSessionDomain.spec.luau`
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
- `src/ServerScriptService/Server/Adapters/CheatRuntimeAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/CheatController.client.luau`
- `src/localization/WildHunter.csv`
- `src/localization/WildHunter.rojo.csv` *(generated)*
- `src/ReplicatedStorage/Core/LocalizationKeys.luau` *(generated)*

### Out of Scope (Do NOT touch)
- Account reset and zero-damage cheat behavior.
- Gems, hunter exp, inventory, or DataStore schema.
- `docs/GDD.md`, `docs/ARCHITECTURE.md`, `docs/DATA_SCHEMA.md`.

## 3. Reference (Optional — KDS Reuse)
- None. Extend the existing `CheatRules` catalog and `CheatRuntimeAdapter` request path.

## 4. Specification & Data Contracts
- **Inputs / Types**:
  ```luau
  export type CheatId = "ResetAccountData" | "ZeroDamage" | "SetGold"
  export type SetGoldMode = "Set" | "Add"
  export type SetGoldSpec = { amount: number, mode: SetGoldMode }

  function CheatRules.parseSetGold(param1: unknown, param2: unknown): (boolean, string?, SetGoldSpec?)
  function IdleSessionDomain.setGold(profile: PlayerProfile, amount: number): (boolean, PlayerProfile | string)
  function IdleLoopAdapter.setGold(userId: number, amount: number): boolean
  ```
- **Rules & Edge Cases**:
  1. Param 1 is the gold amount. Empty, non-numeric, NaN, Inf, negative, or above `BigNumberRules.MAX_CAP` (`1e250`) is `InvalidParam`.
  2. Param 2 defaults to set. `0` / `set` / `s` replaces gold (0 allowed). `1` / `add` / `a` adds a strictly positive amount through the existing `grantGold` path. Any other mode is `InvalidParam`.
  3. `setGold` clones the profile, writes `gold`, and does not mutate the input. `0` and `MAX_CAP` are valid. The adapter commits and pushes the idle HUD the same way `grantGold` does.
  4. Success code is `GoldSet` and the client shows the resulting gold. Studio-only and rate-limited like the other cheats (`SetGold` cooldown `0.25`).
  5. Strings live in `WildHunter.csv` (`Cheat.SetGold.*`, `Cheat.Result.GoldSet`) with matching `{gold}` placeholders.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `CheatRules` catalog has 3 ids and `parseSetGold` covers set, add, zero, and rejected payloads.
- [x] `IdleSessionDomain.setGold` replaces gold, keeps the input profile, and rejects invalid amounts.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 7. Result
`verify.ps1` PASS 589/589 (74 files). F7 panel lists `SetGold` after the existing two cheats. Mode `0` replaces gold (0 allowed) and mode `1` adds through `grantGold`. Cap is `1e250`. Localization `382 -> 387` keys. DataStore schema is unchanged.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-088.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
