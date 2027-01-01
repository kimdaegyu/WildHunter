# TASK-327: Tamed Storage Capacity Hard Cap Enforcement (Block Hatch & Recall at Max)

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (`scripts/verify.ps1` exit 0 — PASS 1501/1501 tests, 132 files)
- **Pillar**: Idle
- **Prerequisites**: `TASK-325` `DONE` (`MonsterInventoryMaxSlots = 200` in `ConstDataSheet.xlsx` & `IdleSessionDomain`).

## 1. Goal (1-2 sentences)
Enforce the `MonsterInventoryMaxSlots` (`200`) hard capacity cap on Tamed Storage (`inventoryMonsters` / `monsterInventory`) so hatching into storage and recalling deployed beasts into storage are blocked with `"MonsterInventoryFull"` when storage is at or above capacity, while keeping direct-to-Pen hatching, swapping, and dismantling functional.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/PenIdleRules.luau`
- `src/ServerScriptService/Server/Domain/IdleSessionDomain.luau`
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/PenRosterController.client.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau`
- `src/localization/WildHunter.csv` *(sync via `scripts/sync-content.ps1 -LocalizationOnly`; never hand-edit `.rojo.csv` or `LocalizationKeys.luau`)*
- `tests/unit/PenIdleRules.spec.luau`
- `tests/unit/IdleSessionDomain.spec.luau`

### Out of Scope (Do NOT touch)
- `DataConfig.luau` save schema or validation (legacy profiles with `> 200` stored beasts must continue loading cleanly so players can dismantle down).
- `ConstDataSheet.xlsx` (`MonsterInventoryMaxSlots = 200` was already added in `TASK-325`).
- `PenModalView.luau` layout changes, `CageCarryRules`, or dungeon/combat systems.

## 3. Reference (Optional — KDS Reuse)
- Mirrors existing `PenFull` guard in `PenIdleRules.hatchEgg` / `PenIdleRules.deployMonster` and `CARRY_FAILURE_KEYS` banner routing in `IdleHudController.client.luau`.

## 4. Specification & Data Contracts
- **1) Pure Rule Cap Enforcement (`src/ReplicatedStorage/Shared/Rules/PenIdleRules.luau`)**:
  - Extend `PenConfig` with an optional capacity field (optional so legacy unit tests constructing `PenConfig` without it keep working):
    ```luau
    export type PenConfig = {
        maxEggQueue: number,
        maxInventoryMonsters: number?,
        offlineCapSeconds: number,
        ...
    }
    ```
  - Add internal helper:
    ```luau
    local function inventoryLimit(maxInventory: number?): number?
        if type(maxInventory) ~= "number" or maxInventory ~= maxInventory or maxInventory < 1 or maxInventory >= math.huge then
            return nil
        end
        return math.floor(maxInventory)
    end
    ```
  - In `PenIdleRules.hatchEgg(...)`:
    - Check capacity **before** rolling `rng` and **before** removing the egg from `nextState.eggs`:
      - If `destination == "Pen"` and `#state.deployedMonsters >= levelCfg.penSlots`, return `false, "PenFull", nil, nil` (existing behavior).
      - If `destination == "Inventory"`, compute `local limit = inventoryLimit(config.maxInventoryMonsters)`. If `limit ~= nil and #state.inventoryMonsters >= limit`, return `false, "MonsterInventoryFull", nil, nil`.
      - Note: when `destination == "Pen"` and there is a free Pen slot, hatching MUST still succeed even if `#state.inventoryMonsters >= limit`.
  - In `PenIdleRules.recallMonster`:
    - Extend signature with an optional 3rd parameter for backward compatibility:
      ```luau
      function PenIdleRules.recallMonster(
          state: PenState,
          monsterUid: string,
          config: PenConfig?
      ): (boolean, PenState | string)
      ```
    - After confirming `monsterUid` is deployed, if `config ~= nil`, compute `local limit = inventoryLimit(config.maxInventoryMonsters)`. If `limit ~= nil and #state.inventoryMonsters >= limit`, return `false, "MonsterInventoryFull"`.
  - Do NOT block `swapMonster` or `autoDeployBest` at cap (swapping is 1-for-1 and does not increase `#state.inventoryMonsters`).

- **2) Domain & Server Adapter (`IdleSessionDomain.luau` & `IdleLoopAdapter.luau`)**:
  - In `IdleSessionDomain.buildConfig(tables)`:
    - Compute `local monsterInventoryMaxSlots = math.max(1, math.floor(constOr(tables.consts, "MonsterInventoryMaxSlots", 200)))`.
    - Pass `maxInventoryMonsters = monsterInventoryMaxSlots` inside `pen = { ... }` AND keep top-level `monsterInventoryMaxSlots = monsterInventoryMaxSlots`.
  - In `IdleSessionDomain.recallMonster`:
    - Extend signature with optional 3rd parameter:
      ```luau
      function IdleSessionDomain.recallMonster(
          profile: DataConfig.PlayerProfile,
          monsterUid: string,
          config: IdleConfig?
      ): (boolean, DataConfig.PlayerProfile | string)
      ```
    - Forward `if config ~= nil then config.pen else nil` to `PenIdleRules.recallMonster(toPenState(profile), monsterUid, ...)`.
  - In `IdleLoopAdapter.luau` (`elseif action == "RecallMonster" then`):
    - Resolve `local config = requireConfig()` and call `IdleSessionDomain.recallMonster(session.profile, uid, config)`.
    - (`IdleLoopAdapter` already calls `IdleSessionDomain.hatchEgg(session.profile, config, ...)` and forwards `actionReason` on failure.)

- **3) Localization & Client Feedback (`WildHunter.csv`, `PenRosterController.client.luau`, `IdleHudController.client.luau`)**:
  - In `src/localization/WildHunter.csv`, add key `Pen.Err.StorageFull`:
    - `Source` (`en-us`): `Tamed Storage is full! Dismantle beasts to make room.`
    - `ko`: `보관 중인 괴수가 가득 찼습니다! 괴수를 분해해 공간을 비워주세요.`
    - Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly`.
  - In `src/StarterPlayer/StarterPlayerScripts/Client/PenRosterController.client.luau` (`presentToast`):
    - Add branch for `snapshot.actionReason == "MonsterInventoryFull"` (covers both `HatchEgg` from the Cages tab and `RecallMonster` from the Beasts tab):
      ```luau
      elseif snapshot.actionReason == "MonsterInventoryFull" then
          message = tr(LocalizationKeys.Pen_Err_StorageFull)
          color = "#EF4444"
      ```
  - In `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau`:
    - Add `MonsterInventoryFull = LocalizationKeys.Pen_Err_StorageFull` to `CARRY_FAILURE_KEYS` so hatching from a 3D world ProximityPrompt when the modal is closed shows the top banner error toast.

- **Edge Cases**:
  1. `hatchEgg` blocked by `MonsterInventoryFull` must NOT consume `rng` and must NOT remove or mutate the incubating egg in `state.eggs`.
  2. `hatchEgg` with free Pen slot (`#deployedMonsters < penSlots`) succeeds even when `#inventoryMonsters >= maxInventoryMonsters` (goes to `"Pen"`).
  3. `hatchEgg` when both Pen slots AND Tamed Storage are full returns `false, "MonsterInventoryFull"` (`IdleSessionDomain.hatchEgg` auto-resolves destination to `"Inventory"` when `#penMonsters >= slots`).
  4. `recallMonster` at `#inventoryMonsters >= maxInventoryMonsters` returns `false, "MonsterInventoryFull"` without mutating `deployedMonsters` or `inventoryMonsters`; `swapMonster` at cap still succeeds.
  5. Legacy saves with `#inventoryMonsters > maxInventoryMonsters` (e.g. `205/200`) still block further inventory hatches/recalls cleanly, while `dismantleMonsters` / `deployMonster` / `swapMonster` continue to work.
  6. `maxInventoryMonsters = nil`, `0`, `-5`, `NaN`, `math.huge` in custom unit test configs are treated as uncapped (`nil`) so existing tests without the field stay green.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/PenIdleRules.spec.luau` covers:
  - `hatchEgg` to `"Inventory"` blocked at cap with `"MonsterInventoryFull"` (zero RNG calls, egg preserved).
  - `hatchEgg` to `"Pen"` succeeds when Pen has a free slot even if `"Inventory"` is at cap.
  - `recallMonster` blocked at cap with `"MonsterInventoryFull"` and succeeds below cap.
  - `swapMonster` succeeds when `"Inventory"` is at cap.
- [ ] `tests/unit/IdleSessionDomain.spec.luau` covers:
  - `buildConfig` wires `config.pen.maxInventoryMonsters == config.monsterInventoryMaxSlots`.
  - `hatchEgg` (auto-destination) succeeds into Pen when Pen has space at storage cap, and fails with `"MonsterInventoryFull"` when both Pen and storage are full.
  - `recallMonster(profile, uid, config)` fails with `"MonsterInventoryFull"` at cap.
- [ ] `scripts/sync-content.ps1 -LocalizationOnly` succeeds and `Pen.Err.StorageFull` is synced.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + Excel/Localization checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-327.md and implement strictly within its Scope & Files and Data Contracts.
Edit WildHunter.csv (never hand-edit .rojo.csv or LocalizationKeys.luau) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly`.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter PenIdle -SkipContentCheck` and `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter IdleSession -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-327.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
