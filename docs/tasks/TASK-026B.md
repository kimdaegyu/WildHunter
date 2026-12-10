# TASK-026B: Capture Cage Carry Runtime, Boss Auto-Return, Aggro Immunity & Dungeon/PVP Entry Lock

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Claude Sonnet 5.5` *(or `GPT-6.1 / 6.2 Sol` — multi-file Server/Client runtime bridging `IdleLoopAdapter`, `DungeonRuntimeAdapter`, `IdleHudController`, `DungeonHudController`, and `CombatController`)*
- **Status**: DONE
- **Pillar**: Idle / BossAction (Phase 1-D of `docs/ROADMAP_V1.md`)

## 1. Goal (1-2 sentences)
Wire the end-to-end **Capture Cage Carry (`CarryingCage`)** runtime loop across Server and Client: defeating a Dungeon Boss grants a carried Capture Cage welded overhead, clears dungeon mob/boss aggro with damage immunity, automatically returns the player to their 1F Lobby Pen after `CageCarryAutoReturnDelaySec`, persists across disconnects, lets the player place it in their Pen or store it in `cageInventory`, and blocks Dungeon entry & Lobby PVP On whenever carrying a cage or `cageInventory` is full.

## 2. Scope & Files
### Create
- `tests/unit/CarryCageFlow.spec.luau`
  - Pure Lune integration tests covering the full Boss Carry -> Dungeon/PVP lock -> Rejoin persistence (`DataConfig.check` + `IdleSessionDomain.onJoin`) -> Pen placement / Cage Inventory store -> Full Cage Inventory lock -> Pen queue full rollback flow.

### Modify
- `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau`
  - Add `carryBarWidth = 680`, `carryBarHeight = 62` to `ResponsiveUiRules.LOBBY_HUD` and expose `carryBar: Rect` in `LobbyHudLayout` / `computeLobbyHudLayout(metrics)` (anchored `(0.5, 0)` at `y = 160`, same top-center slot as `dummyAutoBanner`).
- `tests/unit/ResponsiveUiRules.spec.luau`
  - Verify `lobby.carryBar` stays inside canvas bounds and has zero overlap with `topStatus`, `offlineBanner`, `bottomLeftGold`, `rightActionRail`, `mobileJumpZone`, `bottomHotbar`, `touchPad`, `topLeftAction`, `leftMenuRail`, `penOpenButton`, and `settingsOpenButton` across all 10 `DEVICES`.
- `src/localization/WildHunter.csv`
  - Add EN + KO localization keys for CarryCage HUD bar, actions, auto-return notice, and Dungeon/PVP entry block reasons, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` to regenerate `WildHunter.rojo.csv` and `LocalizationKeys.luau`.
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
  - Add server bridge APIs: `canEnterDungeon(userId)`, `canEnablePvp(userId)`, `isCarryingCage(userId)`, `startCarryCage(userId, eggId, sourceFloor)`, `getLobbyReturnPosition(userId)`.
  - Wire `"PlaceCarriedCage"`, `"StoreCarriedCage"`, and `"PlaceStoredCage"` actions in `IdleAction` + `RequestGate`.
  - Enforce `IdleSessionDomain.canEnablePvp` inside `"TogglePvp"` (block enabling PVP ON when carrying or cage inventory full; force PVP OFF whenever `startCarryCage` begins).
  - Manage the overhead `CarriedCaptureCage` visual welded above the player's character (`CharacterAdded` + state changes + cleanup on leave) and `player:SetAttribute("CarryingCage", boolean)`.
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
  - Enforce `IdleLoopAdapter.canEnterDungeon(userId)` inside `tryEnter` and expose `entryBlockReason` in `DungeonStateSync` payload (`buildPayload`).
  - On Boss kill Capture Cage drop, call `IdleLoopAdapter.startCarryCage(userId, eggId, floorNumber)` for the first dropped cage and schedule guarded auto-return to 1F Lobby (`IdleLoopAdapter.getLobbyReturnPosition(userId) or LOBBY_RETURN`) after `CageCarryAutoReturnDelaySec` (default `3.0s`).
  - Grant dungeon mob & boss aggro drop + damage immunity whenever `IdleLoopAdapter.isCarryingCage(userId) == true` (`stepFieldSwarm`, `stepFloor`, `damageTelegraph`).
- `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau`
  - Add Style-1 `CarryCageBar` at `LOBBY_HUD.carryBar` (`y = 160`, visible when `snapshot.carryingCage ~= nil`) showing carried cage name + `Place in Pen` (`PlaceCarriedCage`) & `Store in Bag` (`StoreCarriedCage`) buttons.
  - Display a short localized feedback toast (or reuse top toast banner) when `actionOk == false` with `CarryingCage`, `CageInventoryFull`, or `EggQueueFull`.
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau`
  - Read `entryBlockReason` from `DungeonStateSync`, include it in `floorSignature`, render a localized Style-1 warning strip inside the Floor Selector modal when blocked (`CarryingCage` / `CageInventoryFull`), and disable floor `Enter` buttons while blocked.
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
  - Prevent starting weapon attacks/skills when `player:GetAttribute("CarryingCage") == true` (allow movement & normal dodge, never swing weapons while holding a cage overhead).

### Out of Scope (Do NOT touch)
- `DataConfig.luau`, `CageCarryRules.luau`, `DismantleRules.luau`, `DummyAutoTrainRules.luau`, `IdleSessionDomain.luau`, `SignboardUiRules.luau`.
- `LobbyWhiteboxAdapter.luau`, `LobbySignboardController.client.luau`, `EquipmentRuntimeAdapter.luau`, `PenRosterController.client.luau`, `SettingsController.client.luau`.
- Pen fence tier prefab swapping, autonomous beast roaming, 1s floating Gold feedback (handled in `TASK-027`).
- Boss drop Lobby broadcast & Equipment dismantle (handled in `TASK-028`).
- Excel `.xlsx` files and `RemoteNames.luau`.

## 3. Architecture & Safety Constraints
- **Pure Logic Boundary**: `ResponsiveUiRules.luau` MUST remain 100% pure Luau with `--!strict` (ZERO Roblox engine globals).
- **No Unanchored Weld Fall-Through / Physics Drag**: Every part inside the overhead `CarriedCaptureCage` model MUST have `Anchored = false`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `Massless = true`, and be welded via `WeldConstraint` to the cage's `PrimaryPart`, which in turn is welded via `Weld` to `character.Head` (`C0 = CFrame.new(0, 2.4, 0)`) or fallback `HumanoidRootPart` (`C0 = CFrame.new(0, 4.2, 0)`).
- **UITheme `Rim` Rule**: Never place a `UIListLayout` directly on a `Frame` styled with `UITheme.applyPanelStyle(..., { rimColor = ... })` — always put layout containers inside a dedicated `Body` child `Frame` (`ZIndex = 2`).
- **No Duplicate `UIStroke`s & Live Localization**: Create strokes/corners once at widget construction; re-localize all visible text on `Localization.onChanged` with `AutoLocalize = false`.
- **Guarded Auto-Return**: Any `task.delay(autoReturnDelaySec, ...)` timer MUST verify the player is still connected, still on the same dungeon floor, and still carrying a cage before teleporting to the 1F Lobby (never teleport a player who already left or rejoined another floor!).

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau`
- Add to `ResponsiveUiRules.LOBBY_HUD`:
  - `carryBarWidth = 680`
  - `carryBarHeight = 62`
- Add `carryBar: Rect` to `LobbyHudLayout`, computed in `computeLobbyHudLayout(metrics)` anchored `(0.5, 0)` at `posScale = (0.5, 0)`, `posOffset = (0, cfg.topMargin + cfg.topStatusHeight + cfg.offlineBannerGap + cfg.offlineBannerHeight + cfg.dummyAutoBannerGap)` (`y = 160`, `w = 680`, `h = 62`).
  - *(Note: `carryBar` and `dummyAutoBanner` share `y = 160` and are mutually exclusive — players cannot auto-train while carrying a cage; verify `carryBar` against every other Lobby, Combat, Equipment, Pen Roster, Settings, and Top-Left Dungeon cluster across all 10 `DEVICES`.)*

### 4.2 `src/localization/WildHunter.csv` (Add EN + KO Keys)
| Key | `Source` (`en-us`) | `ko` |
|---|---|---|
| `Carry.Banner.Label` | `Carrying: {name}` | `운반 중: {name}` |
| `Carry.Btn.PlacePen` | `Place in Pen` | `울타리 배치` |
| `Carry.Btn.StoreBag` | `Store in Bag` | `가방 보관` |
| `Carry.Toast.Placed` | `Capture Cage placed in Pen!` | `포획 케이지를 울타리에 배치했습니다!` |
| `Carry.Toast.Stored` | `Capture Cage stored in Bag!` | `포획 케이지를 가방에 보관했습니다!` |
| `Carry.Toast.AutoReturn` | `Returning to 1F Lobby with Capture Cage...` | `포획 케이지를 들고 1층 로비로 귀환합니다...` |
| `EntryBlock.CarryingCage` | `Place or store your carried Capture Cage first` | `들고 있는 포획 케이지를 먼저 울타리에 배치하거나 보관하세요` |
| `EntryBlock.CageInventoryFull` | `Cage Inventory is full — place a cage in your Pen first` | `케이지 보관함이 가득 찼습니다 — 먼저 울타리에 배치하세요` |
| `Carry.Err.PenQueueFull` | `Pen cage slots are full — Store in Bag instead` | `울타리 케이지 슬롯이 가득 찼습니다 — 가방에 보관하세요` |

Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` after editing `WildHunter.csv`.

### 4.3 `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
1. **Exported Bridge Functions**:
   ```luau
   function IdleLoopAdapter.canEnterDungeon(userId: number): (boolean, CageCarryRules.EntryBlockReason?)
   function IdleLoopAdapter.canEnablePvp(userId: number): (boolean, CageCarryRules.EntryBlockReason?)
   function IdleLoopAdapter.isCarryingCage(userId: number): boolean
   function IdleLoopAdapter.startCarryCage(userId: number, eggId: number, sourceFloor: number): boolean
   function IdleLoopAdapter.getLobbyReturnPosition(userId: number): Vector3?
   ```
   - `canEnterDungeon` / `canEnablePvp`: return `(false, "CarryingCage")` only when domain reports blocked; if session/config missing, return `(true, nil)` safely so startup never soft-locks.
   - `isCarryingCage(userId)`: returns `session ~= nil and not session.closed and session.profile.carryingCage ~= nil`.
   - `startCarryCage(userId, eggId, sourceFloor)`:
     - Calls `IdleSessionDomain.startCarryCage(session.profile, config, newUid("cage"), eggId, os.time(), sourceFloor)`.
     - On success: commits profile, forces `session.pvpEnabled = false` (`slotState = LobbyLayoutRules.setPvpEnabled(..., false)` + `player:SetAttribute("LobbyPvpEnabled", false)`), syncs `CarryingCage` attribute & overhead visual, calls `pushState(session)`, returns `true`.
   - `getLobbyReturnPosition(userId)`:
     - If player owns a plot (`LobbyWhiteboxAdapter.getPlot(session.slotIndex)`), compute a ground-level point directly in front of the Pen gate: `plot:GetPivot() * CFrame.new(0, 4, -24)` (inside the Lobby plaza right at their entrance, clear of fence & dummy). Returns `nil` if no plot.
2. **Overhead Carried Capture Cage Visual**:
   - Track per-session `characterConn: RBXScriptConnection?` (disconnected in `finalize`).
   - Helper `syncCarryVisual(session)`:
     - Sets `session.player:SetAttribute("CarryingCage", session.profile.carryingCage ~= nil)`.
     - Destroys any existing `character:FindFirstChild("CarriedCaptureCage")`.
     - If `session.profile.carryingCage ~= nil` and `character` exists:
       - Find anchor `Head` (fallback `HumanoidRootPart`) as `BasePart`.
       - Build a compact (`~0.65×` scale) non-colliding, `Massless = true` Capture Cage model named `"CarriedCaptureCage"` styled by `eggGrades[carried.eggId]` (`cageLook` + `gradeColors`, with grade `PointLight`), weld all sub-parts to its `PrimaryPart` (`WeldConstraint`), weld `PrimaryPart` to `anchor` (`Weld` with `C0 = CFrame.new(0, if anchor.Name == "Head" then 2.35 else 4.2, 0)`), and parent to `character`.
   - Call `syncCarryVisual(session)` on `onPlayerAdded` (restores persisted `carryingCage` on rejoin!), on `player.CharacterAdded`, and whenever `carryingCage` transitions (`startCarryCage`, `PlaceCarriedCage`, `StoreCarriedCage`).
3. **`IdleAction` Remotes & `RequestGate`**:
   - Add `PlaceCarriedCage = 0.25`, `StoreCarriedCage = 0.25`, `PlaceStoredCage = 0.25` to `RequestGate.Actions`.
   - `"TogglePvp"`:
     - When toggling OFF -> ON (`not session.pvpEnabled`), check `local ok, reason = IdleSessionDomain.canEnablePvp(session.profile, config)`. If `not ok`, do NOT enable PVP and return `feedback = { action = "TogglePvp", ok = false, reason = reason }`.
   - `"PlaceCarriedCage"`: calls `IdleSessionDomain.placeCarriedCageInPen(session.profile, config, os.time())`; on success commits profile, calls `syncCarryVisual(session)`, sets `feedback = { action = "PlaceCarriedCage", ok = true }`; on failure sets `feedback = { action = "PlaceCarriedCage", ok = false, reason = reason }`.
   - `"StoreCarriedCage"`: calls `IdleSessionDomain.storeCarriedCageInInventory(session.profile, config)`; on success commits profile, calls `syncCarryVisual(session)`, sets `feedback = { action = "StoreCarriedCage", ok = true }`; on failure sets `feedback = { action = "StoreCarriedCage", ok = false, reason = reason }`.
   - `"PlaceStoredCage"`: reads `cageUid = readUid(payload.cageUid)`, calls `IdleSessionDomain.placeStoredCageInPen(session.profile, config, cageUid, os.time())`, commits & sends `feedback`.

### 4.4 `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
1. **Read optional `CageCarryAutoReturnDelaySec`** from `ConstDataSheet` with fallback `3.0`.
2. **Entry Lock (`tryEnter` & `buildPayload`)**:
   - At the start of `tryEnter(player, floorNumber)`:
     ```luau
     local canEnter, blockReason = IdleLoopAdapter.canEnterDungeon(userId)
     if not canEnter then
         pushSync(player, false)
         return
     end
     ```
   - In `buildPayload(userId, openSelector)`:
     ```luau
     local _, entryBlockReason = IdleLoopAdapter.canEnterDungeon(userId)
     ```
     Include `entryBlockReason = entryBlockReason` in the returned payload table.
3. **Aggro Drop & Damage Immunity while `CarryingCage`**:
   - In `stepFieldSwarm`:
     - Set `alive = isAlive(player) and not IdleLoopAdapter.isCarryingCage(userId)` when building `fieldPlayers`.
     - Before `humanoid:TakeDamage(attack.damage)`, also check `not IdleLoopAdapter.isCarryingCage(attack.targetUserId)`.
   - In `stepFloor`:
     - Set `alive = isAlive(player) and not IdleLoopAdapter.isCarryingCage(userId)` when building boss target `candidates`.
   - In `damageTelegraph`:
     - Check `if present and not isInvulnerable(userId, now) and not IdleLoopAdapter.isCarryingCage(userId) then`.
4. **Boss Kill Carry Transition & Guarded Auto-Return**:
   - Track per-user `autoReturnToken: { [number]: number }` (incremented on schedule and on `forgetPlayer` / `tryLeave`).
   - In `applyPlayerBossHit` (`if outcome.bossKilled`):
     - When iterating `rolled.droppedEggIds` for each `userId`:
       - If `carriedEggId == nil` and `IdleLoopAdapter.startCarryCage(userId, eggId, floorNumber)` returns `true`:
         - Set `carriedEggId = eggId` (include `carriedEggId = carriedEggId` in `FieldLootNotify` payload if non-nil).
         - Schedule guarded auto-return:
           ```luau
           local token = (autoReturnToken[userId] or 0) + 1
           autoReturnToken[userId] = token
           task.delay(autoReturnDelaySec, function()
               if autoReturnToken[userId] ~= token then
                   return
               end
               local targetPlayer = Players:GetPlayerByUserId(userId)
               local curWorld = world
               if targetPlayer == nil or targetPlayer.Parent == nil or curWorld == nil then
                   return
               end
               if curWorld.playerFloor[userId] ~= floorNumber or not IdleLoopAdapter.isCarryingCage(userId) then
                   return
               end
               tryLeave(targetPlayer)
           end)
           ```
       - Else: fall back to existing `IdleLoopAdapter.grantDroppedEgg(userId, eggId)`.
   - In `tryLeave(player)`:
     - Increment `autoReturnToken[player.UserId]` to cancel any pending auto-return timer.
     - Compute return point: `local returnPos = IdleLoopAdapter.getLobbyReturnPosition(player.UserId) or LOBBY_RETURN` and call `placeCharacter(player, returnPos.X, returnPos.Y, returnPos.Z)`.

### 4.5 Client Controllers
1. **`IdleHudController.client.luau`**:
   - Extend `IdleSnapshot` with `carryingCage: { uid: string, eggId: number, acquiredAt: number, sourceFloor: number }?`, `cageInventory: { any }?`, `cageInventoryMaxSlots: number?`, `entryBlockReason: string?`, `lastAction: string?`, `actionOk: boolean?`, `actionReason: string?`.
   - Build Style-1 `CarryCageBar` inside `canvas.root` anchored `(0.5, 0)` at `UDim2.new(0.5, 0, 0, LAYOUT.topMargin + LAYOUT.topStatusHeight + LAYOUT.offlineBannerGap + LAYOUT.offlineBannerHeight + LAYOUT.dummyAutoBannerGap)` (`Size = UDim2.fromOffset(LAYOUT.carryBarWidth, LAYOUT.carryBarHeight)`), using an inner `Body` frame (`ZIndex = 2`) with:
     - Left `TextLabel` (`Carry.Banner.Label` with `{ name = localizedCageName }` looked up from `EggDataSheet` `NameKey`).
     - Right two `PopButton`s: `"PlaceInPen"` (`Primary`, `Carry.Btn.PlacePen` -> fires `"PlaceCarriedCage"`) and `"StoreInBag"` (`Action`, `Carry.Btn.StoreBag` -> fires `"StoreCarriedCage"`).
     - `Visible = snapshot ~= nil and snapshot.carryingCage ~= nil`.
   - Add a brief (`3.0s` token-guarded) localized status toast using `banner` (only when offline toast isn't active, or with a dedicated toast priority) whenever `actionOk == false` returns `CarryingCage`, `CageInventoryFull`, or `EggQueueFull`, or `actionOk == true` for `PlaceCarriedCage` (`Carry.Toast.Placed`) / `StoreCarriedCage` (`Carry.Toast.Stored`).
   - Disable `pvpButton` visual hint (or show `Neutral` when `not pvpEnabled and entryBlockReason ~= nil`) — server still enforces and sends `actionReason` so clicking explains why PVP is locked.
2. **`DungeonHudController.client.luau`**:
   - Extend `DungeonSync` with `entryBlockReason: string?` and read `readString(body.entryBlockReason)`.
   - Include `sync.entryBlockReason or ""` inside `floorSignature(sync)` so rows rebuild immediately when carry/bag block clears!
   - Add a localized Style-1 warning strip inside the Floor Selector modal body above `scroll` (`Visible = sync.entryBlockReason ~= nil`; adjusts `scroll` top offset cleanly when visible so nothing clips).
   - Map `"CarryingCage"` -> `LocalizationKeys.EntryBlock_CarryingCage`, `"CageInventoryFull"` -> `LocalizationKeys.EntryBlock_CageInventoryFull`.
   - In `buildRow`: if `sync.entryBlockReason ~= nil`, disable the `Enter` button (`variant = "Neutral"`, `enabled = false`).
3. **`CombatController.client.luau`**:
   - Inside `beginAttack()` and `submit(input)` (for `"Normal"`, `"ChargeStart"`, `"ChargeRelease"`, `"Special"`, `"Skill1"`, `"Skill2"` — keep `"Dodge"` allowed!), return early if `player:GetAttribute("CarryingCage") == true` so players cannot attack while carrying a Capture Cage overhead.

## 5. Edge Cases to Verify
1. **Rejoin Persistence**: Player disconnects with `carryingCage ~= nil` -> profile saves cleanly (`DataConfig.check == true`) -> on rejoin `IdleSessionDomain.onJoin` preserves `carryingCage`, `IdleLoopAdapter` restores the overhead `CarriedCaptureCage` visual and `CarryingCage = true` attribute, and Dungeon/PVP remain locked until placed or stored.
2. **Pen Queue Full While Carrying**: Clicking `Place in Pen` when `#penEggs >= maxEggQueue` leaves `carryingCage` intact (no lost cage!), returns `actionOk = false, actionReason = "EggQueueFull"`, and lets the player click `Store in Bag` instead.
3. **Full Cage Inventory Lock**: Storing the 20th cage clears `carryingCage` but keeps `entryBlockReason == "CageInventoryFull"` so Dungeon entry and PVP ON stay blocked until a cage is placed into the Pen.
4. **Auto-Return Race Safety**: If the player manually clicks "Return to Lobby" or leaves the game during the 3-second auto-return delay, the scheduled `task.delay` token is invalidated and performs zero stray teleports.
5. **10-Device Responsive Layout**: `ResponsiveUiRules.spec.luau` verifies `lobby.carryBar` (`680 × 62` at `y = 160`) has zero overlap with all persistent HUD zones across all 10 `DEVICES`.

## 6. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/CarryCageFlow.spec.luau` passes all assertions (full Boss carry -> Dungeon/PVP block -> rejoin persistence -> Pen full fallback -> Store in Bag -> Bag full lock -> Place stored cage unlocks Dungeon & PVP).
- [x] `tests/unit/ResponsiveUiRules.spec.luau` passes all 10-device layout & non-overlap assertions including `lobby.carryBar`.
- [x] `src/localization/WildHunter.csv` is synced via `scripts/sync-content.ps1 -LocalizationOnly` (`WildHunter.rojo.csv` + `LocalizationKeys.luau`) with zero missing EN/KO translations.
- [x] All created/modified files begin with `--!strict`, contain zero hardcoded player-facing UI strings, follow Style 1 `UITheme` (`Body` frame inside `Rim` panels), and cleanly disconnect all connections on teardown.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.
