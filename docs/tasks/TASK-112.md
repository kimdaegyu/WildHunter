# TASK-112: Studio Grant Boss Capture Cage Cheat

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Infra

## 1. Goal (1-2 sentences)
Add a Studio-only F7 cheat that takes a dungeon floor id and puts that floor's boss Capture Cage into `carryingCage`, the same acquired state as clearing the boss and standing in the 1F lobby with the cage in hand.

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
- Boss drop rolls, `startCarryCage` rules, pen placement, or DataStore schema.
- Account reset, zero-damage, and set-gold cheat behavior.
- `docs/GDD.md`, `docs/ARCHITECTURE.md`, `docs/DATA_SCHEMA.md`.

## 3. Reference (Optional — KDS Reuse)
- None. Extend the existing `CheatRules` catalog and `CheatRuntimeAdapter` request path. Grant through `IdleLoopAdapter.startCarryCage`, the same call the boss-kill path uses.

## 4. Specification & Data Contracts
- **Inputs / Types**:
  ```luau
  export type CheatId = "ResetAccountData" | "ZeroDamage" | "SetGold" | "GrantBossCage"
  export type GrantBossCageSpec = { floor: number }
  export type BossCageFloor = { bossMonsterId: number }
  export type BossCageMonster = { eggDropId: number?, eggDropChance: number }
  export type BossCageGrant = { eggId: number, sourceFloor: number }

  function CheatRules.parseGrantBossCage(param1: unknown, param2: unknown): (boolean, string?, GrantBossCageSpec?)
  function CheatRules.resolveBossCageGrant(
    floor: number,
    floorsByNumber: { [number]: BossCageFloor },
    monstersById: { [number]: BossCageMonster }
  ): (boolean, string?, BossCageGrant?)
  ```
- **Rules & Edge Cases**:
  1. Param 1 is the dungeon floor id (`1`–`15`, the `DungeonDataSheet.Floor` and `carryingCage.sourceFloor` range). Param 2 is ignored.
  2. Empty, non-integer, out-of-range, non-finite, or over-length param 1 returns `InvalidParam`.
  3. A floor missing from the loaded dungeon table returns `UnknownDungeon`.
  4. A floor whose boss has no positive `eggDropId`, or `eggDropChance <= 0`, returns `NoCageDrop`. A positive chance always grants (the cheat skips the drop roll).
  5. The grant is `IdleLoopAdapter.startCarryCage(userId, eggId, floor)`, so the player is holding the cage. If `carryingCage` is already set, return `AlreadyCarrying` and do not place the cage in the pen or bag.
  6. Success code is `CageGranted` and includes `floor` and `eggId`.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] Unit test covers happy path + edge cases listed above.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-112.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
