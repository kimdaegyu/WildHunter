# TASK-325: Gym Cages Instant Placement & Tamed Storage Capacity Display

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (`scripts/verify.ps1` exit 0 — PASS 1498/1498 tests, 132 files)
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
1. Remove the placement cutscene when placing a stored cage from the Gym GUI Cages tab (`Place in Gym` / `PlaceStoredCage`), placing it directly into the next empty incubating slot while keeping the modal usable.
2. Display the Tamed Storage maximum capacity (`{count}/{max}`, e.g., `57/200`) in the Gym GUI Beasts tab header backed by `ConstDataSheet.xlsx` (`MonsterInventoryMaxSlots = 200`).

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/CagePlaceCutsceneRules.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau`
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` *(sync via `scripts/sync-content.ps1 -TablesOnly`; never hand-edit `.txt`)*
- `src/ServerScriptService/Server/Domain/IdleSessionDomain.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/PenRosterController.client.luau`
- `src/localization/WildHunter.csv` *(sync via `scripts/sync-content.ps1 -LocalizationOnly`; never hand-edit `.rojo.csv` or `LocalizationKeys.luau`)*
- `tests/unit/CagePlaceCutsceneRules.spec.luau`
- `tests/unit/IdleSessionDomain.spec.luau`

### Out of Scope (Do NOT touch)
- Carried cage (`PlaceCarriedCage`) or starter egg (`PlaceStarterEgg`) placement cutscenes (must remain intact).
- Hatching cutscene (`CageHatchCutsceneDriver`), `CageCarryRules`, or `DataConfig.luau` save schema.
- Enforcing a hard hatch/recall block at 200 beasts (this ticket introduces the SSOT capacity constant and GUI display only; do NOT change `PenIdleRules.hatchEgg` or `recallMonster` rejection rules).
- Gym workout station unlock levels or offline gold flight VFX (handled in `TASK-326`).

## 3. Reference (Optional — KDS Reuse)
- N/A (all patterns already exist in `CageInventoryMaxSlots` / `EquipInventoryMaxTotal` inside `ConstDataSheet.xlsx`, `IdleSessionDomain.luau`, and `PenRosterController.client.luau`).

## 4. Specification & Data Contracts
- **1) Instant Cages-Tab Placement (No Cutscene for `PlaceStoredCage`)**:
  - In `src/ReplicatedStorage/Shared/Rules/CagePlaceCutsceneRules.luau`, add pure helper:
    ```luau
    function CagePlaceCutsceneRules.shouldPlayForAction(lastAction: string?): boolean
    ```
    - Returns `true` ONLY for `"PlaceCarriedCage"` and `"PlaceStarterEgg"`.
    - Returns `false` for `"PlaceStoredCage"`, `nil`, empty string, or any other string.
  - In `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau`:
    - Update `startPlacement(row)` to guard using `CagePlaceCutsceneRules.shouldPlayForAction(row.lastAction)` instead of matching `"PlaceStoredCage"`:
      ```luau
      if row.actionOk ~= true or not CagePlaceCutsceneRules.shouldPlayForAction(row.lastAction) then
          return
      end
      ```
    - Result: clicking `Place in Gym` in the Gym GUI Cages tab sends `PlaceStoredCage`, the server immediately assigns the cage to the lowest free incubating slot as before, `PenWorldController` skips `CagePlaceCutsceneDriver.play(...)`, and the cage appears directly in the incubating slot.
  - In `src/StarterPlayer/StarterPlayerScripts/Client/PenRosterController.client.luau` (`presentToast`):
    - Add modal toast feedback for `PlaceStoredCage`:
      - When `action == "PlaceStoredCage" and ok`: show `tr(LocalizationKeys.Carry_Toast_Placed)` (`"#22C55E"`).
      - When `action == "PlaceStoredCage" and snapshot.actionReason == "EggQueueFull"`: show `tr(LocalizationKeys.Carry_Err_StoredPenQueueFull)` (`"#F59E0B"`).

- **2) Tamed Storage Maximum Capacity (`{count}/{max}`, e.g. `57/200`)**:
  - In `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx`:
    - Append row:
      - `Key`: `MonsterInventoryMaxSlots`
      - `Value`: `200`
      - `Type`: `number`
      - `Desc`: `Max tamed beasts stored in Tamed Storage (monsterInventory)`
    - Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` to regenerate `ConstDataSheet.txt`.
  - In `src/ServerScriptService/Server/Domain/IdleSessionDomain.luau`:
    - Add `monsterInventoryMaxSlots: number` to `IdleConfig` and `IdleSnapshot`.
    - In `IdleSessionDomain.buildConfig(tables)`, read `monsterInventoryMaxSlots = math.max(1, math.floor(constOr(tables.consts, "MonsterInventoryMaxSlots", 200)))`.
    - In `IdleSessionDomain.buildSnapshot(...)`, include `monsterInventoryMaxSlots = config.monsterInventoryMaxSlots`.
  - In `src/localization/WildHunter.csv` (row for `Pen.Section.Inventory`):
    - Change `Source` (`en-us`): `Tamed Storage ({count})` -> `Tamed Storage ({count}/{max})`
    - Change `ko`: `보관 중인 괴수 ({count})` -> `보관 중인 괴수 ({count}/{max})`
    - Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` to sync `WildHunter.rojo.csv` and `LocalizationKeys.luau`.
  - In `src/StarterPlayer/StarterPlayerScripts/Client/PenRosterController.client.luau`:
    - Add `monsterInventoryMaxSlots: number` to `PenSnapshot` type.
    - In `readSnapshot(payload)`, parse `monsterInventoryMaxSlots = math.max(1, math.floor(finite(row.monsterInventoryMaxSlots, readConst("MonsterInventoryMaxSlots", 200))))`.
    - In `buildModel()`, compute `local storageMax = if snapshot ~= nil then snapshot.monsterInventoryMaxSlots else math.max(1, math.floor(readConst("MonsterInventoryMaxSlots", 200)))` and pass:
      ```luau
      storageTitle = tr(LocalizationKeys.Pen_Section_Inventory, { count = #sortedStorage, max = storageMax }),
      ```
    - Update the fallback snapshot literal passed to `buildBeastInspector(...)` to include `monsterInventoryMaxSlots = storageMax`.

- **Edge Cases**:
  1. `CagePlaceCutsceneRules.shouldPlayForAction(nil)`, `""`, `"PlaceStoredCage"`, `"HatchEgg"` all return `false`; `"PlaceCarriedCage"` and `"PlaceStarterEgg"` return `true`.
  2. If `MonsterInventoryMaxSlots` is missing in custom test tables, `IdleSessionDomain.buildConfig` safely defaults to `200` (`>= 1`).
  3. Existing players with `> 200` stored beasts still render cleanly as `205/200` without errors or crashes.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/CagePlaceCutsceneRules.spec.luau` verifies `shouldPlayForAction` for `"PlaceCarriedCage"`, `"PlaceStarterEgg"`, `"PlaceStoredCage"`, `nil`, and unknown actions.
- [ ] `tests/unit/IdleSessionDomain.spec.luau` verifies `config.monsterInventoryMaxSlots` and `snapshot.monsterInventoryMaxSlots` (both explicit `ConstDataSheet` value and `200` fallback).
- [ ] `scripts/sync-content.ps1` succeeds and `ConstDataSheet.txt` / `WildHunter.rojo.csv` are in sync.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + Excel/Localization checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-325.md and implement strictly within its Scope & Files and Data Contracts.
Edit ConstDataSheet.xlsx and WildHunter.csv (never hand-edit .txt, .rojo.csv, or LocalizationKeys.luau) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` and `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly`.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter CagePlace -SkipContentCheck` and `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter IdleSession -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-325.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
