# TASK-089: Hide Unoccupied Lobby Plots, Live Cage Tame Countdown Fix & Boss-Only 100% Cage Drops

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Hide unoccupied 1F Lobby plots (fences, Training Dummies, rings, pads, and signboards) until claimed by a connected player, fix and upgrade the overhead live taming countdown timer on every incubating Capture Cage (including authored `CaptureCage_G1..G5` prefabs), and enforce boss-only `100%` Capture Cage drops (`0%` for normal/elite field mobs) while keeping new players starting with zero cages.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Table/MonsterDataSheet.xlsx` (then run `scripts/sync-content.ps1` to regenerate `MonsterDataSheet.txt`)
- `src/ServerScriptService/Server/Domain/FieldMobDomain.luau`
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau`
- `tests/unit/FieldMobDomain.spec.luau`
- `tests/unit/DungeonTableLoader.spec.luau`
- `tests/unit/Zone1LayoutAndPreview.spec.luau` (only if boss drop chance assertions change)
- `tests/sim/FieldFarming.spec.luau` (only if normal mob cage drop expectations exist)
- `tests/sim/Zone1EconomyBalance.spec.luau` (only if normal mob / boss drop rate expectations exist)

### Out of Scope (Do NOT touch)
- `EggDataSheet.xlsx` (`PenEggMaxQueue = 8` and `503` hatch pool remain untouched in this ticket).
- `DataConfig.luau` (new players already default to `penEggs = {}`, `carryingCage = nil`, `cageInventory = {}`).
- `Player_CarryCage_*` or `Boss_*` animations and boss companion roaming (handled in `TASK-090`).
- 10-tier Pen fences (`PenFence_Lv1..10`) and 20-stud gate geometry (handled in `TASK-091`).

## 3. Reference (Optional — KDS Reuse)
- Follow existing `Workspace.WildHunterLobby.ChildAdded` / `ChildRemoved` lifecycle listeners in `PenWorldController.client.luau` and `LobbySignboardController.client.luau` (mounting/unmounting a `Plot_XX` model cleanly attaches/detaches all client watchers automatically).

## 4. Specification & Data Contracts

### 4.1 Hide Unoccupied Plots (`LobbyWhiteboxAdapter.luau`)
1. Maintain a server-only parking folder `ServerStorage/WildHunterHiddenPlots` (created/cleared during `LobbyWhiteboxAdapter.init()`).
2. Store `lobbyFolder: Folder?` and `hiddenPlotsFolder: Folder?` at module scope.
3. In `placePlot(...)`:
   - Still clone and initialize all 12 plots (`Plot_01..12`), align to terrain, set initial attributes (`OwnerUserId = 0`, `PenLevel = 1`, `DummyLevel = 1`), and register `plotsBySlot[plot.slotIndex] = clone`.
   - Parent initially unowned plots to `hiddenPlotsFolder` (NOT `Workspace.WildHunterLobby`) so empty slots render **zero** fences, Training Dummies, `DummyAutoRing`s, `EggSlot_1..8` pads, or signboards!
   - `LobbyWhiteboxAdapter.getPlot(slotIndex)` continues returning `plotsBySlot[slotIndex]` regardless of parent.
4. In `LobbyWhiteboxAdapter.setPlotOwner(slotIndex, userId, displayName)`:
   - When `ownerId > 0`:
     - Move `plot.Parent = lobbyFolder` (if not already parented there).
     - **Anti-Stuck Safety**: Before or right after mounting into `Workspace`, check every connected `Player` whose `UserId ~= ownerId` and whose `HumanoidRootPart` XZ lies inside the plot's fence footprint (`localX` within `[-side/2 - 2, side/2 + 2]`, `localZ` within `[-depth/2 - 2, depth/2 + 2]` in `plot:GetPivot():PointToObjectSpace(pos)`). If found, safely nudge that player outward to the front plaza edge (`plot:GetPivot() * CFrame.new(0, 3, -depth/2 - 10)`).
   - When `ownerId == 0`:
     - Reset `setPlotPenTier(slotIndex, 1, nil)` and `setPlotDummyTier(slotIndex, 1)` as today, disable `OwnerAvatarBillboard`, and move `plot.Parent = hiddenPlotsFolder`.

### 4.2 Fix & Upgrade Overhead Taming Countdown Timer (`IdleLoopAdapter.luau` + `PenWorldController.client.luau`)
**Root Causes Being Fixed**:
1. In `IdleLoopAdapter.buildCaptureCageVisual` (line 432–442), authored prefabs (`CaptureCage_G1..G5`) cloned via `PrefabRegistry.clone` keep their prefab name (`"CaptureCage_G4"`) instead of `"CaptureCage"`. Both `IdleLoopAdapter.refreshVisuals` (line 1101) and `PenWorldController.trackCage` (line 448) filter strictly on `model.Name == "CaptureCage"`, silently breaking timer tracking on authored prefabs!
2. `addNameplate` attaches to `token` at a hardcoded `StudsOffset = Vector3.new(0, 2.3, 0)`, ignoring `UI_Overhead` or taller prefab bounding boxes.

**Required Changes**:
1. In `IdleLoopAdapter.buildCaptureCageVisual`:
   - When `PrefabRegistry.clone(...)` succeeds, explicitly set **`clone.Name = "CaptureCage"`** before returning `primary`.
2. In `IdleLoopAdapter.refreshVisuals` (cage creation):
   - Set attributes on `token`:
     - `CageUid = egg.uid`, `EggId = egg.eggId`, `CageSlotIndex = slotNumber`, `EggNameKey = eggNames[egg.eggId] or ""`, `HatchPlacedAt = egg.placedAt`, `HatchReadyAt = egg.hatchReadyAt`, `IsCageReady = ready`.
   - Anchor `Nameplate` (`BillboardGui`) cleanly above the cage:
     - Prefer `UI_Overhead` Attachment on the cage model if present (`StudsOffset = Vector3.new(0, 1.0, 0)`), else compute top Y from `cageModel:GetBoundingBox()` (`boxMaxY - token.Position.Y + 1.35`), clamped to at least `2.6` studs above `token`.
   - Upgrade `Nameplate` BillboardGui (stud-scaled **`UDim2.fromScale(6.2, 2.2)`**, `MaxDistance = 90`, `LightInfluence = 0`, `AlwaysOnTop = false`):
     - Dark semi-transparent rounded backdrop (`Frame` with `UICorner`, `UIStroke`, `BackgroundTransparency = 0.25`, `BackgroundColor3 = Color3.fromRGB(15, 23, 42)`).
     - `NameLabel` (top `42%`, `TextScaled = true`, `UITextSizeConstraint MaxTextSize = 24`, displays localized cage name).
     - `TimerLabel` (middle `38%`, `TextScaled = true`, `UITextSizeConstraint MaxTextSize = 28`, `Font = GothamBlack`, high-contrast amber/cyan while incubating, emerald `#22C55E` when ready).
     - `ProgressBg` + `ProgressFill` (bottom `14%`, horizontal fill bar showing `math.clamp((now - placedAt) / math.max(1, readyAt - placedAt), 0, 1)`).
     - Keep backward compatibility if a legacy `Label` is found in tests/older cages.
3. In `PenWorldController.client.luau`:
   - Update `CAGE_TIMER_INTERVAL` to `0.25` seconds for crisp countdown ticks.
   - In `resolveCageModel` / `trackCage`: match `model:IsA("Model") and (model.Name == "CaptureCage" or resolveCageCore(model) ~= nil)` where `CageUid` attribute exists on core so no cage can ever be missed.
   - In `writeCageTimer(cage)`:
     - Compute `remaining = readyAt - Workspace:GetServerTimeNow()`.
     - Update `NameLabel.Text` with localized `EggNameKey`.
     - If `remaining > 0`:
       - `TimerLabel.Text = PenWorldRules.formatRemainingTime(remaining)`
       - `TimerLabel.TextColor3 = Color3.fromRGB(251, 191, 36)` (amber gold)
       - Update `ProgressFill.Size = UDim2.fromScale(progress, 1)` (using `HatchPlacedAt` and `HatchReadyAt`).
     - Else (`remaining <= 0`):
       - `TimerLabel.Text = Localization.getText(LocalizationKeys.Common_Ready, nil)`
       - `TimerLabel.TextColor3 = Color3.fromRGB(52, 211, 153)` (emerald ready)
       - `ProgressFill.Size = UDim2.fromScale(1, 1)`.

### 4.3 Boss-Only 100% Capture Cage Drops (`MonsterDataSheet.xlsx` + `FieldMobDomain.luau`)
1. **Excel Data Update (`src/ReplicatedStorage/Shared/Table/MonsterDataSheet.xlsx`)**:
   - For all rows where `IsBoss = FALSE` (`Id = 1, 2, 3, 11, 12, 13` — both normal and elite field mobs):
     - Clear `EggDropId` (blank) and set `EggDropChance = 0`.
   - For all rows where `IsBoss = TRUE` (`Id = 101`, `AshWyvern`):
     - Keep `EggDropId = 503` and set **`EggDropChance = 1`** (`100%` guaranteed drop).
   - Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` so `MonsterDataSheet.txt` is synchronized cleanly.
2. **Domain Guard (`FieldMobDomain.rollMonsterDrops`)**:
   - Enforce boss-only cage drop in pure logic:
     ```luau
     local eggChance = monster.eggDropChance
     if monster.isBoss == true and monster.eggDropId ~= nil and isFinite(eggChance) and eggChance > 0 and rng() < eggChance then
         table.insert(droppedEggIds, monster.eggDropId)
     end
     ```
   - Even if a non-boss monster row has a positive `eggDropChance` in a test fixture or future sheet mistake, `rollMonsterDrops` MUST return an empty `droppedEggIds` list unless `monster.isBoss == true`.
   - When `monster.isBoss == true` and `eggDropChance >= 1`, `rng()` in `[0, 1)` always satisfies `rng() < eggChance` (100% guaranteed).
3. **Update Affected Tests**:
   - `tests/unit/DungeonTableLoader.spec.luau`: update expected `moss.eggDropChance` (`0`), `ash.eggDropChance` (`1`).
   - `tests/unit/FieldMobDomain.spec.luau`:
     - Verify non-boss normal & elite mobs NEVER drop eggs even with `rng = 0` or nonzero fixture `eggDropChance`.
     - Verify boss (`isBoss = true`, `eggDropChance = 1`) ALWAYS drops `{ 503 }` even when `rng()` returns `0.999999`.
   - Check and update `tests/sim/FieldFarming.spec.luau`, `tests/sim/Zone1EconomyBalance.spec.luau`, and `tests/unit/Zone1LayoutAndPreview.spec.luau` if any assertion assumed normal mobs drop eggs or boss drop rate is `0.35`.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `MonsterDataSheet.txt` has `EggDropChance = 0` (and blank `EggDropId`) for all `IsBoss = FALSE` rows, and `EggDropChance = 1` for `IsBoss = TRUE` (`101`).
- [x] `FieldMobDomain.spec.luau` proves normal/elite mobs drop 0 cages and bosses drop cages 100% deterministically.
- [x] `LobbyWhiteboxAdapter` keeps unowned plots out of `Workspace.WildHunterLobby` and mounts/unmounts them cleanly on `setPlotOwner`.
- [x] `IdleLoopAdapter` names cloned cage prefabs `"CaptureCage"` and builds stud-scaled overhead countdown `BillboardGui` with progress bar.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content sync + `lune`).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 7. Implementation Note
- `verify.ps1`: `PASS 589/589 (74 files)`.
- Non-boss rows `1, 2, 3, 11, 12, 13` have a blank `EggDropId` and `EggDropChance = 0`. Boss `101` keeps `503` at chance `1`.
- Unowned plots park in `ServerStorage/WildHunterHiddenPlots` and mount into `Workspace.WildHunterLobby` on claim. Claiming nudges other players out of the fence footprint.
- Cloned cage prefabs are named `CaptureCage`. The overhead plate is a stud-scaled countdown with name, timer, and progress bar. The client refreshes it every `0.25s`.
- `tests/sim/IdleProgression.spec.luau` now allows a blank `EggDropId` so the sheet integrity check matches boss-only drops. `Zone1EconomyBalance.spec.luau` needed no assertion change.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-089.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
After editing MonsterDataSheet.xlsx, run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Then run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, and report changed files and test summary concisely.
```
