# TASK-066: Slot-Dungeon Party Join / Boss Sync Hotfix, Rojo Prefab Protection & Tackle Key Cleanup

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(small, fully specified adapter/client hotfix + Rojo config + localization sync — zero guesswork)*
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE
- **Pillar**: HackAndSlash / Infra

## 1. Goal (1-2 sentences)
Fix three runtime bugs discovered during the post-`TASK-057` Antigravity review so party dungeon `Join (참가)` works across both live players and Studio Local Server negative `UserId`s and boss hits sync HUDs immediately, while restoring `"$ignoreUnknownInstances": true` on Studio-managed asset folders in `default.project.json` and removing the orphaned `Combat.Tackle.Btn` localization key.

## 2. Scope & Files
### Create / Modify
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `default.project.json`
- `src/localization/WildHunter.csv`
- `src/localization/WildHunter.rojo.csv` *(regenerated via `scripts/sync-content.ps1`)*
- `src/ReplicatedStorage/Core/LocalizationKeys.luau` *(regenerated via `scripts/sync-content.ps1`)*
- `tests/unit/DungeonRuntimeDomain.spec.luau`

### Out of Scope (Do NOT touch)
- `DungeonRuntimeDomain.luau` core logic, `DungeonLayoutRules.luau`, `DungeonTableLoader.luau`, `DungeonDataSheet.xlsx`.
- `CombatController.client.luau`, `CombatRuntimeAdapter.luau`, `CombatActionFSM.luau`, `CombatSessionDomain.luau`.
- `AnimationContractRules.luau` (`Player_Greatsword_Tackle_01` remains in the legacy clip catalog for now).
- `docs/GDD.md`, `docs/DATA_SCHEMA.md`, `docs/ARCHITECTURE.md`, `docs/ASSET_SPEC.md`, `docs/UI_GUIDELINES.md` *(already synced)*.

## 3. Reference (Optional — KDS Reuse)
- None required; builds directly on `TASK-057` (`DungeonRuntimeAdapter.luau`, `DungeonHudController.client.luau`) and `TASK-064` (`WildHunter.csv`).

## 4. Specification & Data Contracts

### 4.1 Fix Party Dungeon `Join (참가)` Parsing (`DungeonHudController.client.luau`)
In `readFloor(value: unknown): FloorRow?` (lines ~217–240), preserve the three party-join fields that `DungeonRuntimeAdapter` already sends:
```luau
local function readUserId(value: unknown): number?
	local parsed = readNumber(value)
	if parsed == nil or parsed == 0 or parsed ~= math.floor(parsed) then
		return nil
	end
	return parsed
end
```
Update the returned `FloorRow` table inside `readFloor`:
```luau
	local joinOwnerUserId = readUserId(row.joinOwnerUserId)
	return {
		floor = floor,
		nameKey = nameKey,
		unlockHunterLv = unlockHunterLv,
		entryMode = readString(row.entryMode),
		playerCount = playerCount,
		maxPlayers = maxPlayers,
		bossNameKey = if bossNameKey ~= nil then bossNameKey else "",
		bossAlive = row.bossAlive == true,
		canJoin = row.canJoin == true and joinOwnerUserId ~= nil,
		joinOwnerUserId = if row.canJoin == true then joinOwnerUserId else nil,
	}
```
- **Invariant**: Negative integer `joinOwnerUserId` (`-1`, `-2` in Roblox Studio Local Server multiplayer tests) MUST be accepted; `0`, fractional numbers, `NaN`, `Inf`, and non-numbers MUST yield `nil` (and force `canJoin = false`).
- `floorSignature(sync)` and `addRow(sync, floor)` already read `floor.entryMode`, `floor.canJoin`, and `floor.joinOwnerUserId` — keep them intact and verify `addRow` enables the `Join` button when `canJoin == true` and neither `blocked` nor `locked`.

### 4.2 Fix Boss Hit Immediate Sync & Studio Negative `UserId` Join (`DungeonRuntimeAdapter.luau`)
1. **Boss Hit Immediate HUD Sync (`applyPlayerBossHit`, line ~4243)**:
   - Change `pushFloor(floorNumber)` to:
     ```luau
     pushFloor(ownerId)
     ```
   - `pushFloor` is keyed by instance `ownerUserId` (not content floor number `1..15`), so passing `ownerId` ensures every hunter in that boss instance receives immediate HP / Stun / Knockdown / PartBreak HUD updates on hit.
2. **Negative `UserId` Support on `JoinFloor` (`onDungeonAction`, line ~3712–3716)**:
   - Add a dedicated helper beside `readFloor`:
     ```luau
     local function readUserId(value: unknown): number?
     	if
     		type(value) ~= "number"
     		or value ~= value
     		or value == 0
     		or value <= -math.huge
     		or value >= math.huge
     		or value ~= math.floor(value)
     	then
     		return nil
     	end
     	return value
     end
     ```
   - In `elseif action == "JoinFloor" then`, replace `local ownerUserId = readFloor(body.ownerUserId)` with `local ownerUserId = readUserId(body.ownerUserId)`.
   - Keep `readFloor(body.floor)` strictly positive integer (`> 0`) for floor numbers (`1..15`).
   - Also double-check there are no other `pushFloor(floorNumber)` calls in `DungeonRuntimeAdapter.luau` where a content floor number `1..15` is passed instead of `ownerUserId`. *(Note: the Heartbeat loops iterating `occupiedFloors()` already iterate `ownerUserId` keys; renaming their loop variable from `floorNumber` to `ownerUserId` is optional/nice-to-have for clarity.)*

### 4.3 Restore Rojo Protection for Studio-Managed Asset Folders (`default.project.json`)
Add `"$ignoreUnknownInstances": true` to the two Studio-authored asset mount nodes inside `default.project.json`:
```json
      "Animations": {
        "$path": "src/ReplicatedStorage/Animations",
        "$ignoreUnknownInstances": true
      },
```
and:
```json
      "Prefabs": {
        "$path": "src/ServerStorage/Prefabs",
        "$ignoreUnknownInstances": true
      }
```
- Do NOT alter any other node, port, or `globIgnorePaths` entry in `default.project.json`.

### 4.4 Remove Orphaned `Combat.Tackle.Btn` Localization Key
1. Remove the `Combat.Tackle.Btn,Tackle,,,태클` row from `src/localization/WildHunter.csv`.
2. Run:
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1
   ```
   so `src/localization/WildHunter.rojo.csv` and `src/ReplicatedStorage/Core/LocalizationKeys.luau` (removing `Combat_Tackle_Btn`) stay 100% synchronized (`300 -> 299` keys).
3. Verify zero remaining references to `Combat.Tackle.Btn` or `Combat_Tackle_Btn` across `src/` and `tests/`.

### 4.5 Automated Unit Test Coverage (`tests/unit/DungeonRuntimeDomain.spec.luau`)
Add a unit test case verifying slot-instanced party creation and joining with **Studio Local Server negative `UserId`s** (e.g., creator `ownerUserId = -1` on Slot 1 creates a `Party` floor like B2F -> `originY == -500`, second hunter `userId = -2` joins `-1`'s instance via `joinInstance` -> `memberOwner[-2] == -1`, `playerFloor[-2] == 2`, and boss hits / dissolve work cleanly with negative IDs).

### 4.6 Edge Cases
- `JoinFloor` payload with `ownerUserId = 0`, `NaN`, `math.huge`, `-math.huge`, `1.5`, or `"abc"` MUST be rejected safely without throwing.
- `DungeonHudController.readFloor` receiving `canJoin = true` with missing/invalid `joinOwnerUserId` MUST yield `canJoin = false, joinOwnerUserId = nil`.
- `DungeonHudController.readFloor` receiving `canJoin = true, joinOwnerUserId = -1` MUST preserve `canJoin = true, joinOwnerUserId = -1` and `entryMode = "Party"`.
- `default.project.json` MUST remain valid JSON parseable without syntax errors.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `DungeonHudController.client.luau` `readFloor` parses `entryMode`, `canJoin`, and `joinOwnerUserId` (including negative integer Studio `UserId`s; rejecting `0`, floats, `NaN`, `Inf`).
- [x] `DungeonRuntimeAdapter.luau` `applyPlayerBossHit` calls `pushFloor(ownerId)` and `JoinFloor` parses `ownerUserId` via `readUserId` (accepting negative integers, rejecting `0`/non-integers).
- [x] `default.project.json` has `"$ignoreUnknownInstances": true` on both `ReplicatedStorage.Animations` and `ServerStorage.Prefabs`.
- [x] `Combat.Tackle.Btn` is removed from `src/localization/WildHunter.csv`, `WildHunter.rojo.csv`, and `LocalizationKeys.luau` via `scripts/sync-content.ps1`.
- [x] `tests/unit/DungeonRuntimeDomain.spec.luau` tests negative-`UserId` (`-1`, `-2`) party instance creation, join, and dissolution.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content-check + all Lune tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 7. Completion Note
- **Date**: `2026-12-15`
- **Model**: `Grok 4.7 High`
- **verify.ps1**: `PASS 493/493 (67 files)` after `sync-content.ps1` (`300 -> 299` keys)
- **Changed**: `DungeonHudController.client.luau` (`readFloor` keeps `entryMode` / `canJoin` / negative `joinOwnerUserId`), `DungeonRuntimeAdapter.luau` (`pushFloor(ownerId)` on boss hit, `JoinFloor` uses `readUserId`), `default.project.json` (`$ignoreUnknownInstances` on Animations and Prefabs), localization trio, `DungeonRuntimeDomain.spec.luau` (Studio `-1`/`-2` party create, join, hit, dissolve). Heartbeat `pushFloor` already iterates owner ids from `occupiedFloors()`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-066.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` and then `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
