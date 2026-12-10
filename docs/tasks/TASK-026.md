# TASK-026: 1F Lobby Clickable Upgrade Signboards, Floating Owner Avatar Portrait & Dummy 5-Stud Auto-Train

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Claude Sonnet 5.5` *(or `Claude Opus 5.5` / `GPT-6.1+ Sol` — multi-file Server/Client runtime + 3D SurfaceGui/BillboardGui + ContextActionService priority + ResponsiveUiRules)*
- **Status**: DONE
- **Pillar**: Idle (Phase 1-C of `docs/ROADMAP_V1.md`)

## 1. Goal (1-2 sentences)
Deliver the 1F Lobby physical interaction loop: clickable 3D **`PenUpgradeSign`** (on the front fence) and **`DummyUpgradeSign`** (beside the Training Dummy) `SurfaceGui` upgrade buttons, a floating circular **Roblox Avatar HeadShot + Name** `BillboardGui` high above each owned Pen, and **Training Dummy 5-stud circular auto-training** with live `+Mastery/s` HUD banner, floating `+Mastery` hit popups, and `Space`/Jump immediate exit to 5 studs right of the dummy.

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Rules/SignboardUiRules.luau`
  - 100% pure Luau `--!strict` module evaluating upgrade signboard button state (`"Affordable" | "Unaffordable" | "MaxLevel"`) and building validated Roblox `AvatarHeadShot` thumbnail URIs.
- `tests/unit/SignboardUiRules.spec.luau`
  - Lune unit tests covering `SignboardUiRules.evaluateUpgrade` (affordable, unaffordable, exact cost, max level, NaN/Inf/negative inputs) and `SignboardUiRules.formatAvatarHeadshotUri` (valid IDs, default & custom supported sizes, zero/negative/non-integer/NaN IDs).
- `src/StarterPlayer/StarterPlayerScripts/Client/LobbySignboardController.client.luau`
  - Client controller mounting interactive Style-1 `SurfaceGui` upgrade buttons in `PlayerGui` adorned to the local player's `PenUpgradeSign` and `DummyUpgradeSign`, and running the `DummyAutoTrainRules` 5-stud auto-train loop, floating `+Mastery` world popups, live `+Mastery/s` `ResponsiveCanvas` banner, and `Space`/Jump exit.

### Modify
- `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau`
  - Tighten `LOBBY_HUD.actionRailHeight = 202` (3 remaining quick actions: `PlaceStarterEgg`, `HatchEgg`, `TogglePvp`), add `dummyAutoBannerGap = 10`, `dummyAutoBannerWidth = 520`, `dummyAutoBannerHeight = 48` to `LOBBY_HUD`, and expose `dummyAutoBanner: Rect` in `LobbyHudLayout` / `computeLobbyHudLayout(metrics)`.
- `tests/unit/ResponsiveUiRules.spec.luau`
  - Verify `lobby.dummyAutoBanner` stays inside bounds and never overlaps any Lobby, Combat, Equipment, Pen Roster, Settings, or Top-Left Dungeon button across all 10 `DEVICES`.
- `src/localization/WildHunter.csv`
  - Add 6 EN + KO keys for Upgrade Signboards and Dummy Auto-Train banner, then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` to regenerate `WildHunter.rojo.csv` and `LocalizationKeys.luau`.
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`
  - Add `PenUpgradeSign` (on `FenceFrontLeft` facing `-Z`), `DummyUpgradePost` + `DummyUpgradeSign` (6.8 studs to `-X` of `TrainingDummy`, facing `-Z`), `DummyAutoRing` (5-stud radius glowing ground ring around `TrainingDummy`), and floating `OwnerAvatarAnchor` + stud-scaled `OwnerAvatarBillboard` (circular HeadShot + `DisplayName`, high above Pen center at `Y = 16`). Update `setPlotOwner` to toggle/update `OwnerAvatarBillboard` and set `OwnerDisplayName` attribute.
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
  - Retire legacy `HIT_PROMPT` (`ProximityPrompt`) on `TrainingDummy`.
  - Validate optional `payload.autoTrain == true` on `"HitDummy"` (reject if player is farther than `config.dummyAuto.autoRadiusStuds + 3` studs horizontally from their own plot's `TrainingDummy`).
  - Add `"ExitDummyTrain"` action (`RequestGate` cooldown `0.25s`) that authoritatively repositions the player to `DummyAutoTrainRules.computeExitPosition(dummyPos, dummyFacing, config.dummyAuto.exitOffsetRightStuds)`.
  - Return `ActionFeedback` on `"UpgradePen"` and `"UpgradeDummy"`.
- `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau`
  - Remove the redundant `UpgradePen`, `UpgradeDummy`, and `HitDummy` buttons from `RightActionRail` (keeping `PlaceEgg`, `HatchEgg`, `TogglePvp` cleanly aligned in the 202px rail).
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
  - In `"WildHunterCombatDodge"` (`ContextActionService` handler for `Enum.KeyCode.Space`), return `Enum.ContextActionResult.Pass` immediately when `player:GetAttribute("DummyAutoTraining") == true` so `Space` exits dummy auto-training cleanly instead of dodging.

### Out of Scope (Do NOT touch)
- `DataConfig.luau`, `CageCarryRules.luau`, `DismantleRules.luau`, `DummyAutoTrainRules.luau`, `IdleSessionDomain.luau`.
- `DungeonRuntimeAdapter.luau`, `DungeonHudController.client.luau`, `CombatRuntimeAdapter.luau`, `EquipmentRuntimeAdapter.luau`, `PenRosterController.client.luau`, `SettingsController.client.luau`.
- Capture Cage overhead carrying / boss auto-return / Dungeon & PVP lock runtime (handled in `TASK-026B`).
- Pen level fence Prefab swapping & autonomous beast roaming (handled in `TASK-027`).
- Excel `.xlsx` files and `RemoteNames.luau`.

## 3. Architecture & Safety Constraints
- **Pure Logic Boundary**: `SignboardUiRules.luau` and `ResponsiveUiRules.luau` MUST remain 100% pure Luau with `--!strict` (ZERO `game`, `workspace`, `Players`, `RunService`, `Instance`, `task`, `typeof`).
- **Interactive `SurfaceGui` Rule (PC + Mobile Reliability)**: Interactive clickable `SurfaceGui`s (`PenUpgradeSignGui`, `DummyUpgradeSignGui`) MUST be parented to **`Players.LocalPlayer.PlayerGui`** with `Adornee = signPart` (NEVER parent clickable `TextButton`s inside `Workspace` where mobile/desktop click delivery fails and per-player localization/affordability collides).
- **3D `BillboardGui` Stud Scaling Only (`docs/UI_GUIDELINES.md` §4)**: `OwnerAvatarBillboard` and floating `+Mastery` popups MUST use stud-based `UDim2.fromScale(studsW, studsH)` — NEVER `UDim2.fromOffset(...)`.
- **Style 1 Theme & Zero Hardcoded Strings**: All signboard and banner colors MUST come from `UIThemeTokens` / `UITheme`, and every player-facing string MUST come from `Localization` + `LocalizationKeys` with `AutoLocalize = false`.
- **Clean Lifecycle**: Disconnect all `RBXScriptConnection`s, unbind `ContextActionService`, clear `DummyAutoTraining` attribute, and destroy GUIs/popups on `script.Destroying`.

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Rules/SignboardUiRules.luau`
```luau
export type UpgradeButtonState = "Affordable" | "Unaffordable" | "MaxLevel"
export type UpgradeButtonVariant = "Primary" | "Danger" | "Neutral"

export type SignboardUpgradeView = {
	state: UpgradeButtonState,
	currentLevel: number,
	nextLevel: number?,
	cost: number?,
	buttonVariant: UpgradeButtonVariant,
	canClick: boolean,
}

local SignboardUiRules = {}

function SignboardUiRules.evaluateUpgrade(currentLevel: number, gold: number, nextCost: number?): SignboardUpgradeView
function SignboardUiRules.formatAvatarHeadshotUri(userId: number, sizePx: number?): string
```
- **Rules & Edge Cases**:
  1. `evaluateUpgrade(currentLevel, gold, nextCost)`:
     - Normalizes `currentLevel` to integer `>= 1` (fallback `1` if invalid/NaN/Inf/`< 1`).
     - Normalizes `gold` to finite `>= 0` (fallback `0` if invalid/NaN/Inf/`< 0`).
     - If `nextCost == nil` or non-finite or `< 0`: returns `{ state = "MaxLevel", currentLevel = lv, nextLevel = nil, cost = nil, buttonVariant = "Neutral", canClick = false }`.
     - If `safeGold >= nextCost`: returns `{ state = "Affordable", currentLevel = lv, nextLevel = lv + 1, cost = nextCost, buttonVariant = "Primary", canClick = true }`.
     - Otherwise (`safeGold < nextCost`): returns `{ state = "Unaffordable", currentLevel = lv, nextLevel = lv + 1, cost = nextCost, buttonVariant = "Danger", canClick = false }`.
  2. `formatAvatarHeadshotUri(userId, sizePx?)`:
     - Requires finite positive integer `userId >= 1` (`type(userId) == "number"`, finite, `userId == math.floor(userId)`). Returns `""` otherwise.
     - Resolves `sizePx` to the nearest allowed Roblox headshot dimension from `{ 100, 150, 180, 352, 420 }` (default `180` if `nil` or invalid).
     - Returns `string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=%d&h=%d", userId, resolvedSize, resolvedSize)`.

### 4.2 `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau`
- Update `ResponsiveUiRules.LOBBY_HUD`:
  - `actionRailHeight = 202` (3 buttons × 62 + 2 gaps × 8)
  - Add `dummyAutoBannerGap = 10`, `dummyAutoBannerWidth = 520`, `dummyAutoBannerHeight = 48`.
- Add `dummyAutoBanner: Rect` to `LobbyHudLayout` and compute it inside `computeLobbyHudLayout(metrics)` anchored `(0.5, 0)` at `posScale = (0.5, 0)`, `posOffset = (0, cfg.topMargin + cfg.topStatusHeight + cfg.offlineBannerGap + cfg.offlineBannerHeight + cfg.dummyAutoBannerGap)` (`y = 160`, `h = 48`).

### 4.3 `src/localization/WildHunter.csv` (Add EN + KO Keys)
| Key | `Source` (`en-us`) | `ko` |
|---|---|---|
| `Sign.PenUpgrade.Title` | `Pen Upgrade` | `울타리 업그레이드` |
| `Sign.DummyUpgrade.Title` | `Dummy Upgrade` | `목각인형 업그레이드` |
| `Sign.LevelArrow` | `Lv.{current} > Lv.{next}` | `레벨 {current} > 레벨 {next}` |
| `Sign.MaxLevel` | `MAX LEVEL` | `최대 레벨` |
| `Hud.DummyAutoTrain.Banner` | `Auto-Training: +{rate}/s  [Space: Exit]` | `자동 수련 중: +{rate}/초  [Space: 나가기]` |
| `Hud.DummyAutoTrain.TouchBanner` | `Auto-Training: +{rate}/s  [Jump: Exit]` | `자동 수련 중: +{rate}/초  [점프: 나가기]` |

Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` after editing `WildHunter.csv`.

### 4.4 `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`
All plot parts live in `buildWhiteboxTemplate(config, eggOffsets)` (local `-Z` faces the Lobby center `(0, 0, 0)`, so `Enum.NormalId.Front` faces outward toward the plaza):
1. **Read optional `DummyAutoRadiusStuds`** from `ConstDataSheet` with fallback `5` (do NOT error if absent).
2. **`PenUpgradeSign`** (mounted on front face of `FenceFrontLeft` beside the Pen gate):
   - `Part` named `"PenUpgradeSign"`, `Size = Vector3.new(6.8, 4.2, 0.5)`, `CFrame = CFrame.new(-(gateWidth / 2 + 4.2), 3.2, frontZ - thick / 2 - 0.35)`, `Color = Color3.fromRGB(20, 27, 45)`, `Material = Enum.Material.SmoothPlastic`, `Anchored = true`, `CanCollide = false`.
   - Child `Attachment` `"PenUpgradeSign"`.
3. **`DummyUpgradePost` + `DummyUpgradeSign`** (freestanding stand `6.8` studs to local `-X` of `TrainingDummy` — outside the 5-stud auto-train ring and opposite the `+X` Space-exit spot):
   - `Part` named `"DummyUpgradePost"`, `Size = Vector3.new(0.7, 2.2, 0.7)`, `CFrame = CFrame.new(-6.8, 1.1, -config.dummyOffset)`, `Color = SIGN_COLOR`, `Material = Enum.Material.Wood`, `Anchored = true`, `CanCollide = false`.
   - `Part` named `"DummyUpgradeSign"`, `Size = Vector3.new(5.8, 3.6, 0.5)`, `CFrame = CFrame.new(-6.8, 3.6, -config.dummyOffset)`, `Color = Color3.fromRGB(20, 27, 45)`, `Material = Enum.Material.SmoothPlastic`, `Anchored = true`, `CanCollide = false`.
   - Child `Attachment` `"DummyUpgradeSign"`.
4. **`DummyAutoRing`** (visual 5-stud circular zone around `TrainingDummy`):
   - `Part` named `"DummyAutoRing"`, `Shape = Enum.PartType.Cylinder`, `Size = Vector3.new(0.12, autoRadius * 2, autoRadius * 2)`, `CFrame = CFrame.new(0, 0.08, -config.dummyOffset) * CFrame.Angles(0, 0, math.rad(90))`, `Color = Color3.fromRGB(6, 182, 212)`, `Material = Enum.Material.Neon`, `Transparency = 0.72`, `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`.
   - Store `plot:SetAttribute("DummyAutoRadius", autoRadius)` when placing plots.
5. **Floating Circular Owner Avatar Portrait (`OwnerAvatarBillboard`)**:
   - `Attachment` named `"OwnerAvatarAnchor"` under `PlotGround` at `Position = Vector3.new(0, 16.5, 0)`.
   - `BillboardGui` named `"OwnerAvatarBillboard"` under `OwnerAvatarAnchor`:
     - `Size = UDim2.fromScale(8.5, 10.5)` (stud-scaled!), `MaxDistance = 180`, `LightInfluence = 0`, `AlwaysOnTop = false`, `Enabled = false`.
     - Child `Frame` `"AvatarCircle"`: `AnchorPoint = Vector2.new(0.5, 0)`, `Position = UDim2.fromScale(0.5, 0)`, `Size = UDim2.fromScale(0.76, 0.76)`, `BackgroundColor3 = Color3.fromRGB(15, 23, 42)`, `BorderSizePixel = 0`, `UIAspectRatioConstraint` (`AspectRatio = 1`), `UICorner` (`UDim.new(0.5, 0)`), `UIStroke` (`Color = Color3.fromRGB(248, 250, 252)`, `Thickness = 3`).
       - Child `ImageLabel` `"AvatarImage"`: `AnchorPoint = Vector2.new(0.5, 0.5)`, `Position = UDim2.fromScale(0.5, 0.5)`, `Size = UDim2.fromScale(0.92, 0.92)`, `BackgroundTransparency = 1`, `ScaleType = Enum.ScaleType.Fit`, `Image = ""`, `UICorner` (`UDim.new(0.5, 0)`).
     - Child `TextLabel` `"OwnerName"`: `AnchorPoint = Vector2.new(0.5, 1)`, `Position = UDim2.fromScale(0.5, 1)`, `Size = UDim2.fromScale(1, 0.22)`, `BackgroundTransparency = 1`, `Font = Enum.Font.GothamBlack`, `TextColor3 = Color3.fromRGB(248, 250, 252)`, `TextStrokeColor3 = Color3.fromRGB(9, 13, 22)`, `TextStrokeTransparency = 0`, `TextScaled = true`, `AutoLocalize = false`, `Text = ""`, `UITextSizeConstraint` (`MaxTextSize = 36`).
   - In `LobbyWhiteboxAdapter.setPlotOwner(slotIndex, userId, displayName)`:
     - Sets `plot:SetAttribute("OwnerUserId", ownerId)` and `plot:SetAttribute("OwnerDisplayName", labelText)`.
     - Updates `OwnerAvatarBillboard`: if `ownerId > 0`, sets `Enabled = true`, `AvatarImage.Image = SignboardUiRules.formatAvatarHeadshotUri(ownerId)`, and `OwnerName.Text = labelText`; otherwise sets `Enabled = false`, `AvatarImage.Image = ""`, and `OwnerName.Text = ""`.
     - Keeps existing `OwnerSign` text update intact.

### 4.5 `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
1. **Remove legacy `IdleHitPrompt`** from `refreshVisuals` on `TrainingDummy` (do not create a `ProximityPrompt` for dummy hitting; keep `HatchPrompt` on ready Capture Cages intact).
2. **`"HitDummy"` auto-train distance guard**:
   - When `payload.autoTrain == true`, locate the player's owned `Plot_XX` -> `TrainingDummy` (`PrimaryPart` or `Body`) and player's `HumanoidRootPart`. If either is missing or horizontal XZ distance exceeds `config.dummyAuto.autoRadiusStuds + 3`, reject without awarding mastery.
3. **`"ExitDummyTrain"` action**:
   - Register `ExitDummyTrain = 0.25` in `RequestGate` `Actions`.
   - On `"ExitDummyTrain"`, locate the player's owned plot & `TrainingDummy`. Derive `dummyPos` (`{ x, y, z }`) from dummy root and `dummyFacing` (`{ x = look.X, z = look.Z }`) from `plot:GetPivot().LookVector`.
   - Compute `exitPos = DummyAutoTrainRules.computeExitPosition(dummyPos, dummyFacing, config.dummyAuto.exitOffsetRightStuds)`.
   - If the player has a valid character + `HumanoidRootPart`, pivot character cleanly to `CFrame.new(exitPos.x, root.Position.Y, exitPos.z)` (preserving facing or facing outward) and zero `root.AssemblyLinearVelocity`.
4. **`"UpgradePen"` & `"UpgradeDummy"` feedback**:
   - Return `ActionFeedback` (`action`, `ok`, `reason`) in `applyRemote` for both `"UpgradePen"` and `"UpgradeDummy"`.

### 4.6 `src/StarterPlayer/StarterPlayerScripts/Client/LobbySignboardController.client.luau`
1. **Owned Plot Discovery**:
   - Watch `Workspace:FindFirstChild("WildHunterLobby")` (and `Workspace.ChildAdded` for late replication).
   - Track each `Plot_*` child's `GetAttributeChangedSignal("OwnerUserId")` to find the single `Model` where `plot:GetAttribute("OwnerUserId") == player.UserId`.
2. **Interactive Clickable Signboards (`PenUpgradeSignGui`, `DummyUpgradeSignGui`)**:
   - Parent both `SurfaceGui`s directly to `playerGui` (`Face = Enum.NormalId.Front`, `SizingMode = Enum.SurfaceGuiSizingMode.FixedSize`, `CanvasSize = Vector2.new(420, 260)`, `MaxDistance = 45`, `LightInfluence = 0`, `Active = true`, `ResetOnSpawn = false`).
   - Adorn to owned plot's `PenUpgradeSign` and `DummyUpgradeSign` (`Enabled = true` only while adorned to an owned plot).
   - Visual layout (Style 1 via `UITheme` + `UIThemeTokens`, matching the reference video):
     - Full-bleed dark slate panel (`UITheme.applyPanelStyle` with `SurfacePanel` gradient + `StrokeDark` + `StrokeRim` + `UICorner`).
     - Top `TextLabel`: localized `Sign.PenUpgrade.Title` or `Sign.DummyUpgrade.Title` (`AutoLocalize = false`, `Font = GothamBlack`).
     - Middle `TextLabel`: localized `Sign.LevelArrow` (`{ current = view.currentLevel, next = view.nextLevel }`) when `view.nextLevel ~= nil`, else `Sign.MaxLevel` (`AutoLocalize = false`).
     - Bottom clickable `TextButton` (`Name = "UpgradeButton"`, `Active = true`):
       - Styled dynamically from `SignboardUiRules.evaluateUpgrade(level, gold, nextCost)`:
         - `view.buttonVariant == "Primary"` -> Emerald gradient (`UIThemeTokens.BUTTONS.Primary`)
         - `view.buttonVariant == "Danger"` -> Crimson gradient (`UIThemeTokens.BUTTONS.Danger`)
         - `view.buttonVariant == "Neutral"` -> Neutral slate gradient (`UIThemeTokens.BUTTONS.Neutral`)
       - Label text: `Common.GoldAmount` (`{ amount = BigNumberRules.format(view.cost) }`) when `view.cost ~= nil`, else `Hud.MaxLevel`.
       - `Activated` handler: debounced `0.2s`; if `view.canClick` then plays `SoundManager.playCue("UiClick")` and calls `idleAction:FireServer("UpgradePen")` / `idleAction:FireServer("UpgradeDummy")`.
   - Re-renders on `IdleStateSync` and `Localization.onChanged`.
3. **Training Dummy 5-Stud Auto-Train Loop & Space/Jump Exit**:
   - Build `dummyAutoConfig` from `ConstDataSheet` optional keys (`DummyAutoRadiusStuds`, `DummyExitOffsetRightStuds`, `DummyAutoAttackIntervalSec`) falling back to `DummyAutoTrainRules.defaultConfig()`.
   - Maintain `autoState = DummyAutoTrainRules.createState()`.
   - On `RunService.Heartbeat(dt)`:
     - Clamp `dt` (`0..0.25`). Locate local player's `HumanoidRootPart` (alive humanoid) and owned plot's `TrainingDummy` (`PrimaryPart` or `Body`) + `dummyFacing` (`plot:GetPivot().LookVector` in XZ).
     - If missing or character dead: if `autoState.isTraining`, reset `autoState = DummyAutoTrainRules.createState()`, clear `player:SetAttribute("DummyAutoTraining", false)`, hide `DummyAutoBanner`.
     - Step `result = DummyAutoTrainRules.step(autoState, playerPos, dummyPos, dt, os.clock(), dummyAutoConfig)`. Update `autoState = result.state`.
     - Sync `player:SetAttribute("DummyAutoTraining", autoState.isTraining)` and `DummyAutoBanner.Visible = autoState.isTraining`.
     - While `autoState.isTraining`:
       - Smoothly face character horizontally toward `dummyPos` (only updating yaw when horizontal distance `> 0.5` studs).
       - Update `DummyAutoBanner` text via `Hud.DummyAutoTrain.Banner` (Keyboard/Gamepad) or `Hud.DummyAutoTrain.TouchBanner` (Touch via `InputMode.get()`), formatting `snapshot.dummyMasteryPerSec` (`BigNumberRules.format` / 1-decimal helper).
       - For `1 .. result.hitCount`:
         - Fire `idleAction:FireServer("HitDummy", { weaponType = activeWeaponType, autoTrain = true })`.
         - Play `SoundManager.playCue("HitLight")` and spawn a short-lived (`0.7s`) stud-scaled floating `BillboardGui` (`UDim2.fromScale(4.5, 1.3)`) above `TrainingDummy` showing `+{amount}` Mastery (when `ClientSettingsStore.get().showDamageText` is true; skip rapid overlap when `reducedVfx` is true).
   - **Exit Trigger (`Space` & Mobile `JumpRequest`)**:
     - Bind `ContextActionService:BindActionAtPriority("WildHunterDummyAutoExit", handler, false, Enum.ContextActionPriority.High.Value + 10, Enum.KeyCode.Space)`:
       - If `UserInputService:GetFocusedTextBox() ~= nil` or `not autoState.isTraining`, return `Enum.ContextActionResult.Pass`.
       - On `Enum.UserInputState.Begin`, run `triggerExit()` and return `Enum.ContextActionResult.Sink`.
     - Connect `UserInputService.JumpRequest` to call `triggerExit()` whenever `autoState.isTraining == true`.
     - `triggerExit()`:
       - Calls `exitResult = DummyAutoTrainRules.exitByJump(autoState, dummyPos, dummyFacing, os.clock(), dummyAutoConfig)`.
       - If `exitResult.exited` and `exitResult.exitPosition ~= nil`:
         - Sets `autoState = exitResult.state`, `player:SetAttribute("DummyAutoTraining", false)`, hides `DummyAutoBanner`.
         - Immediately pivots local character to `CFrame.new(pos.x, root.Position.Y, pos.z)` (zeroing `root.AssemblyLinearVelocity`) so exit feels instantaneous, and fires `idleAction:FireServer("ExitDummyTrain")`.
   - **HUD Banner (`DummyAutoBanner`)**:
     - Mounted inside its own `ResponsiveCanvas.create(playerGui, "WildHunterDummyAutoHud", { displayOrder = 21, resetOnSpawn = false, replaceExisting = true })`.
     - Positioned at `ResponsiveUiRules.LOBBY_HUD.dummyAutoBanner` (`y = 160`, `w = 520`, `h = 48`), Style 1 `SurfacePanel` with `AccentCyan` rim and bold `TextLabel` (`ResponsiveCanvas.fitText(label, 24, 12)`, `AutoLocalize = false`).

### 4.7 Minimal Surgical Updates
- **`IdleHudController.client.luau`**: Remove `penButton` (`UpgradePen`), `dummyButton` (`UpgradeDummy`), `hitButton` (`HitDummy`) from `RightActionRail` and `actionHandles`, leaving `placeButton` (1), `hatchButton` (2), `pvpButton` (3).
- **`CombatController.client.luau`**: Inside `"WildHunterCombatDodge"` handler, add:
  ```luau
  if player:GetAttribute("DummyAutoTraining") == true then
      return Enum.ContextActionResult.Pass
  end
  ```

## 5. Edge Cases to Verify
1. **Unowned Plot / Reassignment**: Empty plots keep `OwnerAvatarBillboard.Enabled == false` and clear `Image`/`Text`; when a player joins and leaves, `OwnerAvatarBillboard` enables with their headshot and disables cleanly on leave.
2. **Signboard Affordability Transitions**: `gold == nextCost - 1` -> `"Unaffordable"` (`Danger`, red, non-clickable); `gold == nextCost` -> `"Affordable"` (`Primary`, emerald, clickable); `nextCost == nil` -> `"MaxLevel"` (`Neutral`, `MAX`, non-clickable).
3. **Signboard Click Isolation**: Clicking `PenUpgradeSignGui` or `DummyUpgradeSignGui` (in `PlayerGui`) sets `gameProcessed = true` so `CombatController` does not fire an attack swing, and `DummyUpgradeSign` sits at `6.8` studs (`-X`) so clicking it never triggers the `5`-stud auto-train zone or blocks the `+5`-stud (`+X`) Space exit.
4. **Space Key Separation**: Pressing `Space` while auto-training exits to `+5` studs right of the dummy without triggering a combat Dodge roll; pressing `Space` outside auto-training continues to trigger Dodge normally.
5. **10-Device Responsive Layout**: `ResponsiveUiRules.spec.luau` proves `lobby.dummyAutoBanner` and tightened `lobby.rightActionRail` (`h = 202`) have zero overlap with every Lobby, Combat, Equipment, Pen Roster, Settings, and Top-Left Dungeon HUD cluster across all 10 `DEVICES`.

## 6. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/SignboardUiRules.spec.luau` passes all assertions (affordability states, exact cost, max level, invalid/NaN inputs, valid/invalid headshot URIs and clamped sizes).
- [x] `tests/unit/ResponsiveUiRules.spec.luau` passes all 10-device layout & non-overlap assertions including `lobby.dummyAutoBanner` and tightened `lobby.rightActionRail`.
- [x] `src/localization/WildHunter.csv` is synced via `scripts/sync-content.ps1 -LocalizationOnly` (`WildHunter.rojo.csv` + `LocalizationKeys.luau`) with zero missing EN/KO translations.
- [x] All created/modified files begin with `--!strict`, contain zero hardcoded player-facing UI strings, use stud-scaled `BillboardGui`s only, and cleanly disconnect/unbind on destroy.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.
