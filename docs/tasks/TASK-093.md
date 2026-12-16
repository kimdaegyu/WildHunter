# TASK-093: Live Cage Tame Countdown Fix, Lobby-Only Carry Action Bar (-0.3 Stud Carry Offset) & Auto-Train Banner Removal

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Fix incubating Capture Cages whose overhead taming countdown freezes on the client due to early `ChildAdded` replication misses or clock skew, hide the `CarryCageBar` (`Place in Pen` / `Store in Bag`) while inside a dungeon until the player returns to the 1F Lobby (with a matching server Lobby guard and `-0.3` stud lower carry height), and completely remove the `Auto-Training` HUD banner during dummy auto-training.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/CageCarryRules.luau`
- `src/ReplicatedStorage/Shared/Rules/PenWorldRules.luau`
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/LobbySignboardController.client.luau`
- `tests/unit/CarryCageFlow.spec.luau`
- `tests/unit/PenWorldRules.spec.luau`

### Out of Scope (Do NOT touch)
- Training Dummy facing direction, upgrade preloading/scale-up reveal, or Pen Fence upgrade Poof VFX (handled in `TASK-094`).
- `WildHunter.csv` localization key deletions (keep existing `Hud.DummyAutoTrain.*` keys in `WildHunter.csv` so localization integrity checks and legacy keys remain untouched; only remove the banner display in `LobbySignboardController.client.luau`).
- `EggDataSheet.xlsx`, `MonsterDataSheet.xlsx`, `DataConfig.luau`, or `DungeonRuntimeAdapter.luau`.
- Running Roblox Studio MCP tools (handled separately in `docs/prompts/CURSOR_MCP_DUMMY_LV5_AND_CAGES_1_5.md`).

## 3. Reference (Optional — KDS Reuse)
- Follow existing `isInDungeon()` pattern in `IdleHudController.client.luau` (lines 837–843) and `isLobbyFloor(player)` in `IdleLoopAdapter.luau` (lines 1533–1539).

## 4. Specification & Data Contracts

### 4.1 Pure Rules (`CageCarryRules.luau` & `PenWorldRules.luau`)
1. **`CageCarryRules.luau`** (zero Roblox globals):
   ```luau
   function CageCarryRules.shouldShowCarryActionBar(
   	carryingCage: CarriedCage?,
   	inDungeon: boolean
   ): boolean

   function CageCarryRules.canResolveCarriedCageAction(
   	carryingCage: CarriedCage?,
   	inDungeon: boolean
   ): (boolean, string?)
   ```
   - `shouldShowCarryActionBar(carryingCage, inDungeon)`: returns `true` **only** when `carryingCage ~= nil and inDungeon ~= true`. Returns `false` whenever `inDungeon == true` or `carryingCage == nil`.
   - `canResolveCarriedCageAction(carryingCage, inDungeon)`:
     - If `carryingCage == nil` -> returns `false, "NoCarriedCage"`.
     - If `inDungeon == true` -> returns `false, "MustBeInLobby"`.
     - Otherwise -> returns `true, nil`.

2. **`PenWorldRules.luau`** (zero Roblox globals):
   ```luau
   function PenWorldRules.computeCageRemainingSeconds(
   	readyAt: number?,
   	now: number?,
   	syncedAt: number?,
   	remainingAtSync: number?
   ): number
   ```
   - Purpose: Compute live remaining taming seconds deterministically without freezing or jumping from server/client clock skew.
   - Rules:
     1. If `syncedAt`, `remainingAtSync`, and `now` are all finite numbers and `remainingAtSync >= 0`:
        - Compute `elapsed = math.max(0, now - syncedAt)`.
        - Return `math.max(0, remainingAtSync - elapsed)`.
     2. Otherwise, if `readyAt` and `now` are finite numbers:
        - Return `math.max(0, readyAt - now)`.
     3. If inputs are `nil`, `NaN`, or `±math.huge`: return `0`.
   - Also add pure helper for progress bar calculation:
     ```luau
     function PenWorldRules.computeCageProgress(
     	totalDurationSec: number?,
     	remainingSec: number?
     ): number
     ```
     - If `totalDurationSec` is non-finite or `<= 0`: return `1` when `remainingSec` is finite and `<= 0`, else `0`.
     - Otherwise clamp `1 - (math.max(0, finiteRemaining) / totalDurationSec)` into `[0, 1]`.

### 4.2 Live Cage Taming Countdown Fix (`IdleLoopAdapter.luau` & `PenWorldController.client.luau`)
**Root Causes Being Fixed**:
- When a `CaptureCage` `Model` replicates to the client under `IdleDynamic`, `dynamic.ChildAdded` can fire before `model.PrimaryPart` or child parts/attributes finish replicating. `PenWorldController.trackCage` currently returns early when `resolveCageCore(model) == nil` and **never retries**, permanently leaving the cage out of `plot.cages` so its `TimerLabel` stays frozen at the server's initial static text.
- Server `os.time()` (integer UTC seconds) vs client `Workspace:GetServerTimeNow()` (float server clock) can also diverge in local Studio/multi-client sessions if not anchored to `Workspace:GetServerTimeNow()`.

**Required Changes**:
1. **`IdleLoopAdapter.luau` (`refreshVisuals`, cage creation)**:
   - On `token` (and ALSO mirrored on the cage root `Model` via `rootModelOf(token)` if present, so the client can read attributes even before `PrimaryPart` settles), set:
     - `HatchPlacedAt = egg.placedAt`
     - `HatchReadyAt = egg.hatchReadyAt`
     - `HatchDurationSec = math.max(1, egg.hatchReadyAt - egg.placedAt)`
     - `HatchSyncedAt = Workspace:GetServerTimeNow()`
     - `HatchRemainingAtSync = math.max(0, egg.hatchReadyAt - now)`
   - Ensure `addCageCountdownPlate` keeps `NameLabel`, `TimerLabel`, and `ProgressFill` names unchanged.
2. **`PenWorldController.client.luau`**:
   - Allow `CageWatch.core: BasePart?` (nullable while replicating) and add `connections: Connections` on `CageWatch` so watchers clean up cleanly when a cage is removed (`untrackCage(plot, model)`).
   - Update `isCageModel(inst)`: return `true` when `inst:IsA("Model")` and (`inst.Name == "CaptureCage"` or `type(inst:GetAttribute("CageUid")) == "string"` or `resolveCageCore(inst) ~= nil`).
   - Update `trackCage(plot, model)`:
     - **NEVER abort permanently when `resolveCageCore(model) == nil`!**
     - Register `plot.cages[model] = watch` immediately with `core = resolveCageCore(model)` (may be `nil` initially).
     - Attach `model.DescendantAdded` and `model:GetPropertyChangedSignal("PrimaryPart")` connections (stored in `watch.connections`) that re-resolve `core` and widgets and immediately call `writeCageTimer(watch)`.
   - In `untrackCage(plot, model)` and `clearDynamic(plot)`: disconnect all `watch.connections` before clearing `plot.cages`.
   - In `onHeartbeat` (every `CAGE_TIMER_INTERVAL = 0.25`s):
     - Before updating timers for a plot, scan `dynamic:GetChildren()` and call `trackCage(plot, child)` for any cage model not yet in `plot.cages` (self-healing safety net).
     - Call `writeCageTimer(cage)` for every entry in `plot.cages`.
   - In `writeCageTimer(cage)`:
     - If `cage.core == nil or cage.core.Parent == nil`, call `resolveCageCore(cage.model)` to refresh `cage.core`.
     - Read attributes from `cage.core` first, falling back to `cage.model` (`HatchReadyAt`, `HatchPlacedAt`, `HatchDurationSec`, `HatchSyncedAt`, `HatchRemainingAtSync`, `EggNameKey`).
     - Compute `now = Workspace:GetServerTimeNow()`.
     - Compute `remaining = PenWorldRules.computeCageRemainingSeconds(readyAt, now, syncedAt, remainingAtSync)`.
     - Compute `totalDuration = if type(durationAttr) == "number" and durationAttr > 0 then durationAttr else (if type(readyAt) == "number" and type(placedAt) == "number" then math.max(1, readyAt - placedAt) else 1)`.
     - Compute `progress = PenWorldRules.computeCageProgress(totalDuration, remaining)`.
     - Always call `bindCageWidgets(cage)` if any widget (`nameLabel`, `timerLabel`, `progressFill`, `label`) is `nil` or unparented.
     - Update `NameLabel`, `TimerLabel` (`PenWorldRules.formatRemainingTime(remaining)` in amber while `remaining > 0`, `Common_Ready` in emerald when `remaining <= 0`), and `ProgressFill.Size = UDim2.fromScale(progress, 1)`.

### 4.3 Lobby-Only Carry Action Bar & `-0.3` Stud Lower Carry Height (`IdleHudController.client.luau` & `IdleLoopAdapter.luau`)
1. **`IdleHudController.client.luau`**:
   - Require `CageCarryRules = require(ReplicatedStorage.Shared.Rules.CageCarryRules)`.
   - In `render()` (around line 852):
     - Change `carryBar.Visible = carried ~= nil` to:
       ```luau
       carryBar.Visible = CageCarryRules.shouldShowCarryActionBar(carried, isInDungeon())
       ```
     - While inside a dungeon (`isInDungeon() == true`), the entire `CarryCageBar` (including `Place in Pen` and `Store in Bag` buttons) MUST stay completely hidden (`Visible = false`).
     - As soon as the player returns to the 1F Lobby (`ActiveDungeonFloor` / `ActiveFloor` clears to `0`/`nil`, which already triggers `render()`), `CarryCageBar` becomes visible with `Place in Pen` and `Store in Bag`.
2. **`IdleLoopAdapter.luau`**:
   - **Carry height (`carryAnchorOf`, lines 686–700)**: lower by exactly `0.3` studs so the carried cage rests cleanly on the hands:
     - `UpperTorso`: `CFrame.new(0, 3.6, 0)` -> **`CFrame.new(0, 3.3, 0)`**
     - `Torso` (R6): `CFrame.new(0, 3.6, 0)` -> **`CFrame.new(0, 3.3, 0)`**
     - `HumanoidRootPart`: `CFrame.new(0, 4.6, 0)` -> **`CFrame.new(0, 4.3, 0)`**
   - **Server Lobby guard (`applyRemote`, lines 1920–1941)**:
     - For `action == "PlaceCarriedCage"` and `action == "StoreCarriedCage"`, check `CageCarryRules.canResolveCarriedCageAction(session.profile.carryingCage, not isLobbyFloor(session.player))`.
     - If not allowed (e.g. player is still inside a dungeon), do **NOT** mutate `session.profile`; return `feedback = { action = action, ok = false, reason = reason }`.

### 4.4 Remove Auto-Training HUD Banner Completely (`LobbySignboardController.client.luau`)
- Completely remove the `DummyAutoBanner` (`dummyBanner`, `bannerBody`, `bannerPadding`, `bannerText`) UI creation and all writes to `dummyBanner.Visible` / `bannerText.Text` inside `LobbySignboardController.client.luau`.
- Keep all auto-training gameplay mechanics intact: clockwise orbiting around the dummy, `DummyAutoTraining` attribute, Space/Jump exit, floating `+X` mastery popups (`showMasteryPopup`), active gold floor ring (`setTrainingRing`), and camera focus on the dummy.
- Ensure no unused variables or Selene warnings remain (`formatRate`, `InputMode`, or `Hud_DummyAutoTrain_*` references if no longer used in `LobbySignboardController.client.luau`).

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/CarryCageFlow.spec.luau` verifies `CageCarryRules.shouldShowCarryActionBar` returns `false` when `inDungeon == true` (even if carrying a cage) and `true` only when `carryingCage ~= nil and inDungeon == false`, and verifies `canResolveCarriedCageAction` rejects dungeon calls with `"MustBeInLobby"`.
- [x] `tests/unit/PenWorldRules.spec.luau` verifies `computeCageRemainingSeconds` (synced clock path, fallback `readyAt - now` path, clamping negative/`NaN`/`±math.huge` to `0`) and `computeCageProgress` (`0..1` bounds, zero/invalid duration edge cases).
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content sync + `lune`). Scoped tests pass. Full gate is `FAIL 2/602`: `CombatTableLoader.spec` and `CombatTimelines.spec` still expect `DodgeMoveDist=11` while the pre-existing working-tree `ConstDataSheet` value is `15`. Those files are outside this ticket.
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 7. Implementation Result
- Live cage timers register before `PrimaryPart` exists, rebind on `DescendantAdded` / `PrimaryPart`, and count down from `HatchSyncedAt` + `HatchRemainingAtSync` (fallback `HatchReadyAt - now`).
- `CarryCageBar` is hidden in a dungeon. Server `PlaceCarriedCage` / `StoreCarriedCage` return `MustBeInLobby` without mutating the profile. Carry weld is `0.3` studs lower.
- `DummyAutoBanner` UI is removed. Orbit, mastery popups, floor ring, and dummy camera remain.
- `verify.ps1`: stylua + selene passed. Lune `FAIL 2/602` on the pre-existing `DodgeMoveDist` mismatch above. TASK-093 cases are in the 600 passing tests.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-093.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
