# TASK-135: Studio Set Hunter Level Cheat

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Infra

## 1. Goal (1-2 sentences)
Add a Studio-only F7 cheat that takes one hunter level and sets the profile to that level, with experience toward the next level cleared and skill points reconciled to the new level.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/CheatRules.luau`
- `tests/unit/CheatRules.spec.luau`
- `src/ServerScriptService/Server/Domain/EquipmentSessionDomain.luau`
- `tests/unit/EquipmentSessionDomain.spec.luau`
- `src/ServerScriptService/Server/Adapters/EquipmentRuntimeAdapter.luau`
- `src/ServerScriptService/Server/Adapters/CheatRuntimeAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/CheatController.client.luau`
- `src/localization/WildHunter.csv`
- `src/localization/WildHunter.rojo.csv` *(generated)*
- `src/ReplicatedStorage/Core/LocalizationKeys.luau` *(generated)*

### Out of Scope (Do NOT touch)
- Hunter EXP curve, skill-tree node data, or DataStore schema.
- Existing reset, zero-damage, gold, and boss-cage cheats.
- `docs/GDD.md`, `docs/ARCHITECTURE.md`, `docs/DATA_SCHEMA.md`, `docs/HANDOFF.md`.

## 3. Reference (Optional — KDS Reuse)
- None. Extend the existing cheat catalog. Apply the level through `EquipmentSessionDomain` so skill points use `reconcileSkillState`.

## 4. Specification & Data Contracts
- **Inputs / Types**:
  ```luau
  export type CheatId = "ResetAccountData" | "ZeroDamage" | "SetGold" | "GrantBossCage" | "SetHunterLevel"
  export type SetHunterLevelSpec = { level: number }

  function CheatRules.parseSetHunterLevel(param1: unknown, param2: unknown): (boolean, string?, SetHunterLevelSpec?)
  function EquipmentSessionDomain.setHunterLevel(
    profile: DataConfig.PlayerProfile,
    data: EquipmentTableLoader.LoadedEquipmentData,
    level: number
  ): (boolean, DataConfig.PlayerProfile | string)
  ```
- **Rules & Edge Cases**:
  1. Param 1 is the hunter level. Param 2 is ignored.
  2. Empty, non-integer, below 1, above 999, non-finite, or over-length param 1 returns `InvalidParam`.
  3. A level with no `HunterLevelDataSheet` row returns `UnknownLevel`.
  4. Success sets `hunterLevel`, sets `hunterExp` to 0, and runs `reconcileSkillState` so free skill points and ranks match that level.
  5. Success code is `HunterLevelSet` and includes `level`. The adapter refreshes hunter attributes, the equipment state, and max HP when the level changes.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] Unit test covers happy path + edge cases listed above.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-135.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
