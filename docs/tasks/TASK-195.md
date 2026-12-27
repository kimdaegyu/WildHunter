# TASK-195: CageBag 100 Slots + Pen-Only Carry Actions & Floor Guide Arrow

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (verify.ps1 exit 0; PASS 1034/1034 tests, 110 files)
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Increase the Capture Cage Bag (`cageInventory`) capacity from 20 to 100 slots, restrict carrying-cage placement/storage actions (`Place in Pen` / `Store in Bag`) so they activate only while the player is inside their own 1F Pen fence, and render a ground-level guideline arrow under the player's feet pointing to their Pen whenever carrying a cage outside it.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` *(update `CageInventoryMaxSlots` from `20` to `100`, then run `scripts/sync-content.ps1 -TablesOnly` to regenerate `ConstDataSheet.txt`)*
- `src/localization/WildHunter.csv` *(add EN+KO keys for Pen-entry hint/error, then run `scripts/sync-content.ps1 -LocalizationOnly` to regenerate `WildHunter.rojo.csv` and `LocalizationKeys.luau`)*
- `src/ReplicatedStorage/Shared/Rules/CageCarryRules.luau`
- `src/ServerScriptService/Server/Domain/IdleSessionDomain.luau` *(fallback default `20` -> `100`)*
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau` *(server-side Pen bounds check for `PlaceCarriedCage` / `StoreCarriedCage`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau` *(Pen bounds gate for `CarryCageBar` buttons + floor chevron guide beam to own Pen)*
- `src/StarterPlayer/StarterPlayerScripts/Client/PenRosterController.client.luau` *(fallback default `20` -> `100`)*
- `tests/unit/CarryCageFlow.spec.luau`
- `tests/unit/DummyAutoAndIdleCarryDomain.spec.luau`
- `tests/sim/Zone1EconomyBalance.spec.luau`

### Out of Scope (Do NOT touch)
- Do NOT hand-edit generated files (`ConstDataSheet.txt`, `WildHunter.rojo.csv`, `LocalizationKeys.luau`); always regenerate via `scripts/sync-content.ps1`.
- Do NOT change `DataConfig` / `PlayerStore` schema keys or rename `cageInventory` / `penEggs`.
- Do NOT touch dungeon combat, camera, warp gate, or `DungeonHudController.client.luau`.

## 3. Reference (Optional — KDS Reuse)
- Reuse existing `TelegraphVfxAssets.getTextureUrl("LineChevron")` (`rbxassetid://98473458763609`, used in `BossTelegraphController.luau`) for the animated ground chevron guide beam from player feet to own Pen.
- Own plot bounds attachments: `PlotGround` -> `PenBoundsMin` and `PenBoundsMax` (`IdleLoopAdapter.luau` lines 1272-1288 and `PenWorldController.client.luau` lines 35-37).

## 4. Specification & Data Contracts
- **A. CageBag Capacity = 100 (Item 6)**:
  1. In `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx`, change `CageInventoryMaxSlots` row value from `20` to `100`.
  2. Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` to regenerate `src/ReplicatedStorage/Shared/Table/ConstDataSheet.txt`.
  3. Update hardcoded fallback constants from `20` to `100` in:
     - `src/ServerScriptService/Server/Domain/IdleSessionDomain.luau` (`constOr(tables.consts, "CageInventoryMaxSlots", 100)`)
     - `src/StarterPlayer/StarterPlayerScripts/Client/PenRosterController.client.luau` (`readConst("CageInventoryMaxSlots", 100)`)
  4. Update hardcoded `20` expectations in `tests/unit/CarryCageFlow.spec.luau`, `tests/unit/DummyAutoAndIdleCarryDomain.spec.luau`, and `tests/sim/Zone1EconomyBalance.spec.luau` to `100`.

- **B. Pure Pen Bounds & Guide Rules (`src/ReplicatedStorage/Shared/Rules/CageCarryRules.luau`)**:
  ```luau
  export type PenGuideTarget = {
      active: boolean,
      targetX: number,
      targetZ: number,
      distance: number,
  }

  -- Returns true if (x, z) lies inside [minX - margin, maxX + margin] x [minZ - margin, maxZ + margin]
  -- (normalizing min/max order automatically). Non-finite inputs return false. Default margin = 0.
  function CageCarryRules.isPointInsidePenBounds(
      x: number,
      z: number,
      minX: number,
      minZ: number,
      maxX: number,
      maxZ: number,
      margin: number?
  ): boolean

  -- When carrying a cage in the lobby and outside own Pen bounds, returns active = true and the
  -- target point (clamped closest point inside Pen or Pen center if already on edge) + planar distance.
  -- Returns active = false when not carrying, in dungeon, non-finite inputs, or already inside Pen.
  function CageCarryRules.computePenGuideTarget(
      carryingCage: CarriedCage?,
      inDungeon: boolean,
      playerX: number,
      playerZ: number,
      minX: number,
      minZ: number,
      maxX: number,
      maxZ: number
  ): PenGuideTarget

  -- Backward-compatible optional 3rd parameter `insideOwnPen: boolean?`.
  -- Existing 2-arg callers (insideOwnPen == nil) behave unchanged.
  -- When insideOwnPen == false, returns (false, "MustBeInsidePen").
  function CageCarryRules.canResolveCarriedCageAction(
      carryingCage: CarriedCage?,
      inDungeon: boolean,
      insideOwnPen: boolean?
  ): (boolean, string?)

  -- Pure helper for HUD carry action bar button enablement.
  function CageCarryRules.canActivateCarryActionMenu(
      carryingCage: CarriedCage?,
      inDungeon: boolean,
      insideOwnPen: boolean
  ): boolean
  ```
  - **Rules & Edge Cases**:
    1. `isPointInsidePenBounds` must handle swapped bounds (`minX > maxX` or `minZ > maxZ`), negative/non-finite `margin` (clamp `margin >= 0` or default `0`), and NaN/Inf coordinates (return `false`).
    2. `computePenGuideTarget`: aim toward the Pen interior point (e.g., center `(cx, cz)` of the Pen bounds, or clamped point pulled `2` studs inward toward center so the beam clearly leads inside the fence gate). When `isPointInsidePenBounds(playerX, playerZ, ...)` is `true`, return `{ active = false, targetX = cx, targetZ = cz, distance = 0 }`.
    3. `canActivateCarryActionMenu` returns `true` iff `carryingCage ~= nil and inDungeon ~= true and insideOwnPen == true`.

- **C. Localization (`src/localization/WildHunter.csv`)**:
  - Add 2 keys and run `scripts/sync-content.ps1 -LocalizationOnly`:
    - `Carry.Hint.MoveToPen`: EN = `Move inside your Pen to place or store`, KO = `울타리 안으로 들어가 배치하거나 보관하세요`
    - `Carry.Err.MustBeInsidePen`: EN = `Enter your Pen to place or store the Capture Cage`, KO = `울타리 안에서만 포획 케이지를 배치하거나 보관할 수 있습니다`

- **D. Server Enforcement (`src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`)**:
  - Add helper `isPlayerInsideOwnPen(session: Session): boolean`:
    - Look up the player's own plot (`LobbyWhiteboxAdapter.getPlot(session.slotIndex)` or matching `OwnerUserId`).
    - Read `PlotGround` -> `PenBoundsMin` / `PenBoundsMax` attachments, convert player `HumanoidRootPart.Position`, `minAtt.WorldPosition`, and `maxAtt.WorldPosition` into `plot:GetPivot():PointToObjectSpace(...)`, and call `CageCarryRules.isPointInsidePenBounds(localPos.X, localPos.Z, minLocal.X, minLocal.Z, maxLocal.X, maxLocal.Z, 1.5)` (small 1.5 stud server tolerance for network latency).
    - If plot/bounds/character cannot be found, return `false`.
  - In `PlaceCarriedCage` / `StoreCarriedCage` handler (around line 2076):
    - Pass `isPlayerInsideOwnPen(session)` as the 3rd arg to `CageCarryRules.canResolveCarriedCageAction(session.profile.carryingCage, not isLobbyFloor(session.player), insidePen)`.
    - If blocked with `"MustBeInsidePen"`, return `feedback = { action = action, ok = false, reason = "MustBeInsidePen" }` without modifying profile.

- **E. Client UI & Floor Guide Arrow (`src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau`)**:
  1. Map `MustBeInsidePen = LocalizationKeys.Carry_Err_MustBeInsidePen` in `CARRY_FAILURE_KEYS`.
  2. Resolve own plot in `Workspace.WildHunterLobby` (`child:GetAttribute("OwnerUserId") == player.UserId`), reading `PlotGround` (`PenBoundsMin` / `PenBoundsMax`) into plot-local space (`plot:GetPivot():PointToObjectSpace(...)`) just like the server.
  3. While carrying a cage in lobby:
     - `CarryCageBar` stays visible so the player sees the carried cage icon/grade, **but** `carryPlaceButton:setEnabled(insideOwnPen)` and `carryStoreButton:setEnabled(insideOwnPen)` are enabled **only** when `insideOwnPen == true`.
     - When `insideOwnPen == false`, update `carryLabel.Text` (or a dedicated sub-caption / banner) to include `Localization.getText(LocalizationKeys.Carry_Hint_MoveToPen)` so the player knows why the buttons are disabled.
     - Note: When `carryPlaceButton` or `carryStoreButton` is disabled (`not insideOwnPen`), clicking it must NOT fire the remote.
  4. **Floor Guideline Arrow (under player's feet -> own Pen)**:
     - Create a lightweight client-only guide visual (`Part` carrier or two `Attachment`s on an anchored invisible `Part` in `Workspace`, `CanCollide=false`, `CanQuery=false`, `CanTouch=false`, `CastShadow=false`) with an animated `Beam`:
       - `Texture = TelegraphVfxAssets.getTextureUrl("LineChevron")` (fallback solid strip if empty)
       - `TextureMode = Enum.TextureMode.Wrap`, `TextureLength = 5`, `TextureSpeed = 2.4`
       - `FaceCamera = false` (orient `Attachment.CFrame` so the ribbon lies flat on the ground!)
       - `Width0 = 2.2`, `Width1 = 2.2`, bright golden-emerald `ColorSequence`, `LightEmission = 0.85`, smooth fade transparency at ends.
       - Start point: right under the player's feet (`root.Position.X`, `groundY + 0.25`, `root.Position.Z`) where `groundY = root.Position.Y - humanoid.HipHeight - root.Size.Y * 0.5`.
       - End point: world-space target from `CageCarryRules.computePenGuideTarget(...)` at `plotGroundTopY + 0.25`.
     - Update on `RunService.RenderStepped` (or `Heartbeat`) ONLY when carrying a cage in the lobby; disable/hide immediately when `guide.active == false` (entered Pen, no longer carrying, in dungeon, or `FullSafeModalOpen == true`), and destroy cleanly on script cleanup / `PlayerRemoving`.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `ConstDataSheet.txt` synced with `CageInventoryMaxSlots = 100`; `WildHunter.rojo.csv` and `LocalizationKeys.luau` synced with both new `Carry.*` keys.
- [ ] Unit tests in `tests/unit/CarryCageFlow.spec.luau` cover:
  - `CageInventoryMaxSlots == 100`
  - `CageCarryRules.isPointInsidePenBounds` (inside, outside, boundary, swapped min/max, margin, NaN/Inf)
  - `CageCarryRules.computePenGuideTarget` (outside -> active with valid target/distance, inside -> inactive, dungeon/no-cage -> inactive)
  - `CageCarryRules.canResolveCarriedCageAction` (`insideOwnPen == false` -> `"MustBeInsidePen"`, `true` -> allowed, `nil` -> backward-compatible allowed)
  - `CageCarryRules.canActivateCarryActionMenu`
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-195.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Never hand-edit generated files (ConstDataSheet.txt, WildHunter.rojo.csv, LocalizationKeys.luau); run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` after editing ConstDataSheet.xlsx and WildHunter.csv. Do NOT update docs/HANDOFF.md.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Carry -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-195.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
