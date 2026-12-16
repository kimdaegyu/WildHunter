# TASK-097: Lobby, TopBar Settings, Mid-Right Beasts & Bottom-Left Stats HUD Cleanup

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Refactor WildHunter's surrounding HUD zones (`Top-Left`, `Top-Center`, `Top-Right`, `Mid-Right`, and `Bottom-Left`) to match the confirmed Roblox-native layout: remove the Lobby Dungeon button and TopStatusStrip, move Settings to a Roblox-TopBar circular gear icon, move Beasts to a mid-right icon-only square button, remove `Place Cage`/`Tame Beast`/`PVP` from the right rail, and switch Bottom-Left to a clean borderless icon+number stack (Friend Bonus, Weapon Mastery, Gold).

## 2. Scope & Files
### Prerequisite
- Requires `TASK-096` (`UIThemeTokens`, `ResponsiveUiRules`, `DiabloHudRules`).

### Create / Modify
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/SettingsController.client.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/PenRosterController.client.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau`

### Out of Scope (Do NOT touch)
- Do NOT touch `CombatController.client.luau` or build the Diablo bottom-center orb HUD (handled in `TASK-098`).
- Do NOT implement actual Roblox friend detection (`Players:GetFriendsAsync` / server gold+mastery multiplier math) — ONLY build the Friend Bonus UI row wired to `DiabloHudRules.computeFriendBonus` (hidden when `0`).
- Do NOT touch `EquipmentHudController.client.luau` (Left-Middle `Equipment` / `Craft` / `Skills` buttons stay as-is).
- Do NOT touch server adapters (`ServerScriptService/`), DataStore schemas, or 3D world controllers (`PenWorldController`, `LobbySignboardController`).

## 3. Reference
- Confirmed layout guidelines: `docs/UI_GUIDELINES.md` Section 2.
- Pure layout & display rules from `TASK-096`: `ResponsiveUiRules`, `DiabloHudRules`, `UIThemeTokens`.

## 4. Specification & Data Contracts

### 4.1 `DungeonHudController.client.luau` — Remove Lobby Dungeon Button
1. **Lobby (`activeFloor == nil`)**:
   - Hide `menuButton.root` (`menuButton.root.Visible = false`). Players enter Dungeons exclusively via the 1F Lobby center portal (`DungeonPortal` ProximityPrompt still triggers server `openSelector = true` -> opens `DungeonFloorSelector` modal cleanly!).
2. **Inside Dungeon (`activeFloor ~= nil`)**:
   - Show `menuButton.root` (`Return to Lobby`) and `openPartyButton` / `partyOpenBadge` using the updated `ResponsiveUiRules.DUNGEON_HUD` top-left offset (`y = 78` below the Roblox TopBar & circular Settings gear) so they never overlap TopBar icons or the Left-Middle rail.
3. Preserve all Boss 4-Axis HUD, Floor Selector modal, Boss Preview modal, and reward toast functionality untouched.

### 4.2 `SettingsController.client.luau` — Circular Gear Button Next to Roblox TopBar
1. Remove the old top-right `PopButton` (`SettingsMenu`) from `ResponsiveCanvas`.
2. Mount a dedicated lightweight `ScreenGui` named `"WildHunterSettingsTopbar"` with:
   - `ScreenInsets = Enum.ScreenInsets.TopbarSafeInsets`
   - `IgnoreGuiInset = false`
   - `ResetOnSpawn = false`
   - `ZIndexBehavior = Enum.ZIndexBehavior.Sibling`
   - `DisplayOrder = 26`
3. Inside `"WildHunterSettingsTopbar"`, create a circular dark button (`44×44` px, `AnchorPoint = Vector2.new(0, 0.5)`, `Position = UDim2.new(0, 10, 0.5, 0)`, `BackgroundColor3 = Color3.fromRGB(15, 20, 30)`, `BackgroundTransparency = 0.15`, `UICorner(1, 0)` full circle, subtle dark outer `UIStroke`), containing a crisp centered white gear icon (`⚙` or clean vector/image gear emblem; NO `"Settings"` text label).
   - Clicking toggles `SettingsModal` (which remains mounted inside `WildHunterSettingsHud` on `ResponsiveCanvas` so the modal scales identically across all screens).
   - Add clean hover/press visual feedback and destroy `"WildHunterSettingsTopbar"` cleanly on `AncestryChanged` / cleanup.

### 4.3 `PenRosterController.client.luau` — Mid-Right Square Icon-Only `Beasts` Button
1. Move `menuButton` from top-left to **Mid-Right** using `ResponsiveUiRules.PEN_ROSTER_HUD`:
   - `AnchorPoint = Vector2.new(1, 0.5)`
   - `Position = UDim2.new(1, -24, 0.40, 0)` (keeps button strictly above `Y = 0.66` on every device, completely clear of Mobile `TouchCombatPad`).
   - `Size = UDim2.fromOffset(88, 88)`.
2. Style as a **square warm orange-gold icon-only Roblox Pop button** (using `UIThemeTokens.BUTTONS.Reward` gradient + dark `UIStroke` + rounded `16px` corner + 3D shadow lip):
   - Render a centered crisp **beast paw emblem** (using clean Roblox-native composed circle/oval paw pads or icon asset; **NO text label** on the button face!).
   - Keep `PenRosterModal` (Deploy Best, Lock, Dismantle, etc.) 100% intact.

### 4.4 `IdleHudController.client.luau` — Clear Top Bar, Clean Right Rail, Borderless Bottom-Left Stats
1. **Remove Top-Center `TopStatusStrip` completely**:
   - Delete `topCard` (`PenLevel`, `DummyLevel`, `Mastery`, `EggQueue`, `PenSlots`).
   - Reposition transient top-center banners (`OfflineReward` toast at `y = 14`; `CarryCageBar` and dummy auto-train banner at `y = 76` using `ResponsiveUiRules.LOBBY_HUD`) so they sit cleanly near the top edge without leaving a dead gap.
2. **Clean Up Right-Middle Action Rail**:
   - Remove `placeButton` (`Place Cage`), `hatchButton` (`Tame Beast`), and `pvpButton` (`PVP` moves to `DiabloHudBar` in `TASK-098`).
   - Keep `bagButton` (`CageBag` modal trigger) **strictly conditional**: hidden by default (`Visible = false`), and ONLY shown as a compact `88×88` icon/count button directly below the mid-right `Beasts` button (`y` anchored above `0.66`) when `#cageInventory > 0` so stored capture cages remain accessible.
   - Keep `CarryCageBar`, `OfflineRewardModal`, `CageBag` modal, proximity prompts, VFX/SFX, and `IdleStateSync` listener intact.
3. **Replace `BottomLeftGold` Card with Borderless 3-Row Icon + Number Stack (`BottomLeftStats`)**:
   - Container `BottomLeftStats`: `BackgroundTransparency = 1`, `Active = false` (touch passthrough!), `UIListLayout` (`Vertical`, `VerticalAlignment = Bottom`, `Padding = 6`).
   - Subscribe to `InputMode.onChanged` (and `canvas.onResized`) to position `BottomLeftStats` using `ResponsiveUiRules.computeBottomLeftStatsRect(metrics, mode == "Touch")` so on PC it hugs `(24, bottom - 20)` and on Mobile (`Touch`) it shifts cleanly right of the left movement thumbstick without colliding with the compact Diablo HP orb.
   - **Row 1 (`FriendBonusRow`, `LayoutOrder = 1`)**:
     - Driven by `DiabloHudRules.computeFriendBonus(friendCount)` where `friendCount` reads `player:GetAttribute("FriendCountInServer")` (defaults to `0` -> **`Visible = false`** until future friend-bonus gameplay feature sets it!).
     - Clean green/sky-blue friends icon (`44×44`) + bold outlined value text (`"+20%"`, `GothamBlack`, `MaxTextSize = 32`, `UIStroke` dark outline `#090D16`).
   - **Row 2 (`WeaponMasteryRow`, `LayoutOrder = 2`)**:
     - Driven by `snapshot.activeWeaponType` + `snapshot.masteryByWeapon` (multiplied by `masteryPercentPerPoint`).
     - Clean crossed-sword / weapon mastery icon (`44×44`) + bold outlined percentage value (`formatPct(pct) .. "%"`, e.g., `"2.16K%"`, bright accent `#E879F9` or `#67E8F9`, `GothamBlack`, `MaxTextSize = 34`, dark `UIStroke`). No weapon name text.
   - **Row 3 (`GoldRow`, `LayoutOrder = 3`)**:
     - Driven by `snapshot.gold` formatted via `BigNumberRules.format(gold)`.
     - Shiny gold coin icon (`ItemIconUtil` for `GOLD_ITEM_ID` or styled coin emblem, `44×44`) + bold outlined amount text (`"4.7M"`, `#FDE047`, `GothamBlack`, `MaxTextSize = 38`, dark `UIStroke`).
     - **NO `"Gold"` suffix word** and **NO `+Gold/s` sub-label** (per confirmed Decision #3).

### Edge Cases
1. Player joins with `gold = 0`, `mastery = 0`, `FriendCountInServer = nil` -> `FriendBonusRow` hidden, `WeaponMasteryRow` shows `"0%"`, `GoldRow` shows `"0"`.
2. Resizing a Windows PC window live or switching `Keyboard <-> Touch` dynamically updates `BottomLeftStats` position cleanly without leaking connections.
3. Entering/leaving a Dungeon toggles `DungeonMenu` cleanly (`false` in Lobby, `true` in Dungeon) while `DungeonFloorSelector` still opens via the Lobby portal prompt.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] All 4 modified client controllers pass `--!strict`, `stylua`, and `selene` with zero warnings/errors.
- [x] No hardcoded player-facing text strings introduced; all localized labels keep `AutoLocalize = false` and `ResponsiveCanvas.fitText(...)`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + Excel/Localization checks + `lune`).

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-097.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (leave CombatController.client.luau for TASK-098).
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 7. Implementation Result
- **Status**: DONE (`Grok 4.7 High`)
- **verify.ps1**: `PASS 615/615 (75 files)`
- Lobby hides `DungeonMenu`. Inside a dungeon it shows Return to Lobby at `DUNGEON_HUD` `y = 78`, and the floor selector still opens from the lobby portal.
- Settings is a 44×44 gear on `WildHunterSettingsTopbar` (`TopbarSafeInsets`). The modal stays on `WildHunterSettingsHud`.
- Beasts is an 88×88 mid-right paw button (`PEN_ROSTER_HUD`). Place Cage, Tame Beast, and PVP are gone. Cage Bag is an 88×88 count button under Beasts only when stored cages exist.
- `BottomLeftStats` is a borderless Friend / Mastery / Gold stack. Friend Bonus stays hidden until `FriendCountInServer` is above 0. Offline toast is at `y = 14`; the carry bar is at `y = 76`. There is no dummy auto-train banner (removed in `TASK-093`).
- `CombatController.client.luau` and server adapters were not edited.
