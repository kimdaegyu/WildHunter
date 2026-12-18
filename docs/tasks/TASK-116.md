# TASK-116: Pen Modal Visual Polish & Cross-Platform Layout Fixes (PC + Mobile Mockup Parity)

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Fix every layout, overlap, clipping, and visual-parity defect observed in the PC and Mobile screenshots after `TASK-114`/`TASK-115` so both the `Beasts` and `Cages` tabs of `PenModalView` match the approved 16:9 mockups 1:1 with zero text/icon overlap, zero tile wrapping errors, and zero mobile truncation.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/PenUiRules.luau` *(fix inset padding math `40px` so `UIGridLayout` never wraps `columns - 1`, cap tile size by `modalHeight` so 1 full row + `+Gold/s` pill always fits on Mobile/PC without clipping, cap `incubatingSlotSize <= 132`, and sort `computePossibleBeasts` by `probabilityPct` descending with `monsterId` ascending tie-break)*
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/PenModalView.luau` *(fix Tab icon+text overlap, Header Gold pill icon+text overlap, Income Breakdown icon+text overlap/misalignment, uppercase Beasts section titles, taller `84px` header / `54px` card headers / `42px` action buttons, stacked Inspector Grade & Status chips, full-width Cage Inside chip, crisp Lock button styling, compact `E` badge, beast tile bottom name scrim + grade-bordered `+Gold/s` pill, solid grade pill on Cage Bag tiles, solid emerald `READY!` pill on Incubating slots, framed `Possible Beasts` portraits, and `minTextSize = 4` for mobile safety)*
- `src/StarterPlayer/StarterPlayerScripts/Client/PenRosterController.client.luau` *(use newly pre-synced `LocalizationKeys.Pen_Sort_NewestDesc` when `cageSort == "NewestDesc"`, pass `gradeColor` on `BeastTileModel`, color `Pen Bonus` row value emerald `#22C55E`, format whole-number probabilities cleanly (`70%` vs `33.3%`), and round `storageCells`/`bagCells` to clean full rows without orphan trailing slots)*
- `tests/unit/PenUiRules.spec.luau` *(add regression tests for PC 16:9 `1888×980`, ultrawide iPhone `2305×976`, standard phone `1888×976`, and compact `1200×700` verifying `tileSpan <= leftWidth - 36`, `beastTileSize <= 176`, `incubatingSlotSize <= 132`, and descending probability order in `computePossibleBeasts`)*

### Out of Scope (Do NOT touch)
- Server persistence, `IdleSessionDomain`, `IdleLoopAdapter`, `CageCarryRules`, `PenIdleRules`, `DataConfig`.
- Hatch cutscene (`CageHatchCutsceneRules`, `CageHatchCutsceneDriver`, `PenWorldController`, `CombatController`, `SettingsController`).
- `EquipmentHudController`, `IdleHudController`, `GradeCard.luau`, `PopButton.luau`, `ResponsiveUiRules.luau`, `ResponsiveCanvas.luau`.
- Excel `.xlsx`/`.txt` files, `WildHunter.csv`, `LocalizationKeys.luau`, and atlases (`Pen.Sort.NewestDesc` / `LocalizationKeys.Pen_Sort_NewestDesc` is ALREADY synced by Antigravity!).

## 3. Reference Visuals & Pre-Synced Keys
- **Approved Target Mockups (Match 1:1)**:
  - **Beasts Tab**: `C:/Users/user/.gemini/antigravity/brain/df16a947-621d-4f4b-b5c1-d5b0e249aabf/wildhunter_beasts_tab_ui_mockup_v2_1797540650724.jpg`
  - **Cages Tab**: `C:/Users/user/.gemini/antigravity/brain/df16a947-621d-4f4b-b5c1-d5b0e249aabf/wildhunter_cages_tab_ui_1797540632298.jpg`
- **Pre-Synced Localization Key**:
  - `LocalizationKeys.Pen_Sort_NewestDesc` (`"Newest ↓"` / `"최신순 ↓"`) — already generated in `src/ReplicatedStorage/Core/LocalizationKeys.luau`.

## 4. Specification & Data Contracts

### 4.1 `PenUiRules.luau` (Pure Luau — Zero Roblox Globals)
Keep all existing exported types and function signatures unchanged. Fix two functions:

1. **`PenUiRules.computeModalColumns(modalWidth: number, modalHeight: number, isCompact: boolean): PenModalColumns`**:
   - Constants:
     - `BODY_PAD = 14`
     - `INSET_INNER_PAD = 40` *(true horizontal deduction: `10*2` card inset margin + `8*2` scroll `UIPadding` + `4` slack so `UIGridLayout` NEVER wraps `columns - 1`!)*
     - `TILE_GAP = 8`
     - `INCUBATING_SLOTS = 8`
   - Formula:
     ```luau
     local width = finiteNonNegative(modalWidth)
     local height = finiteNonNegative(modalHeight)
     local gap = if isCompact == true then 10 else 14
     local inner = math.max(0, width - BODY_PAD * 2)
     local content = math.max(0, inner - gap)
     local leftWidth = math.floor(content * 0.66)
     local rightWidth = content - leftWidth
     local available = math.max(0, leftWidth - INSET_INNER_PAD)

     local bodyHeight = math.max(0, height - 104)
     local maxTileByHeight = if bodyHeight > 0
         then math.clamp(math.floor(bodyHeight * 0.21), 112, 168)
         else 168
     local maxTile = if isCompact == true then math.min(maxTileByHeight, 176) else maxTileByHeight

     local beastColumns = 1
     local beastTileSize = 1
     if available > 0 then
         local minCols = math.ceil((available + TILE_GAP) / (maxTile + TILE_GAP))
         local colCap = if isCompact == true then 8 else 7
         beastColumns = math.clamp(minCols, 4, colCap)
         local beastSpan = math.max(0, available - (beastColumns - 1) * TILE_GAP)
         beastTileSize = math.max(1, math.min(maxTile, math.floor(beastSpan / beastColumns)))
     end

     local cageColumns = beastColumns
     local cageTileSize = beastTileSize

     local incubatingSpan = math.max(0, available - (INCUBATING_SLOTS - 1) * TILE_GAP)
     local maxIncubating = if bodyHeight > 0
         then math.clamp(math.floor(bodyHeight * 0.16), 72, 132)
         else 132
     local incubatingSlotSize = if available > 0
         then math.max(1, math.min(maxIncubating, math.floor(incubatingSpan / INCUBATING_SLOTS)))
         else 1
     ```
   - **Edge Case**: When `modalWidth <= 0`, return `leftWidth = 0`, `rightWidth = 0`, `beastColumns = 1`, `beastTileSize = 1`, `cageColumns = 1`, `cageTileSize = 1`, `incubatingSlotSize = 1`.
   - **Invariants verified on all devices (`1888×980` PC, `2305×976` iPhone 20:9, `1888×976` Phone 16:9, `1200×700` compact)**:
     - `beastColumns * beastTileSize + (beastColumns - 1) * 8 <= leftWidth - 36` (zero accidental wrap!).
     - `8 * incubatingSlotSize + 7 * 8 <= leftWidth - 36`.
     - `beastTileSize <= 176` and `incubatingSlotSize <= 132` (never produces giant overflowing tiles on wide phones!).

2. **`PenUiRules.computePossibleBeasts(monsterWeights)`**:
   - After computing `probabilityPct = roundTenth(entry.weight / total * 100)`, **sort `result` descending by `probabilityPct`**, breaking ties by `monsterId` ascending so the primary/highest-chance beast (e.g., `Ash Wyvern 70%`) always appears first like the mockup.

---

### 4.2 `PenModalView.luau` — Exact Visual & Layout Fixes
Add `gradeColor: string` to `BeastTileModel`. Keep all other callback/handle signatures backward-compatible.

1. **Mobile Safe Text Sizing (`makeLabel` & `PopButton`)**:
   - In `makeLabel`: call `ResponsiveCanvas.fitText(label, maxSize, 4)` (instead of `8`) so `UITextSizeConstraint.MinTextSize = 4` allows narrow mobile badges/buttons to scale cleanly without ever clipping text horizontally on `0.35×` phone canvases.
   - Pass `minTextSize = 4` on `PopButton.create` calls inside `PenModalView.luau`.

2. **Header Bar & Tab Icon Overlap Fix (`buildHeader` & `decorateTab`)**:
   - **Root Cause Fixed**: Previously `decorateTab` parented the icon inside `handle.button`, where `UIPadding.PaddingLeft = 40` shifted the icon right onto the text (`x = 50`).
   - **Exact Fix in `decorateTab(handle, iconId)`**:
     - Keep `handle.button.TextXAlignment = Enum.TextXAlignment.Left`.
     - Set `padding.PaddingLeft = UDim.new(0, 50)`, `padding.PaddingRight = UDim.new(0, 14)`.
     - Mount `icon` (`Size = 28×28`, `ZIndex = 6`) onto **`handle.button.Parent or handle.root`** (`FaceMover`, which has NO `UIPadding` and still follows the PopButton hover/press tween!) at `AnchorPoint = Vector2.new(0, 0.5)`, `Position = UDim2.new(0, 14, 0.5, -3)`.
   - **Header Dimensions (Match `EquipmentHudController` & Mockups)**:
     - `header`: `Position = UDim2.fromOffset(10, 8)`, `Size = UDim2.new(1, -20, 0, 76)` (with `body` starting at `y = 92`, `Size = UDim2.new(1, -28, 1, -106)`).
     - `beastsTab`: `Position = UDim2.fromOffset(14, 12)`, `Size = UDim2.fromOffset(184, 52)`, `maxTextSize = 26`.
     - `cagesTab`: `Position = UDim2.fromOffset(206, 12)`, `Size = UDim2.fromOffset(184, 52)`, `maxTextSize = 26`.
     - `cageBadge`: `Size = UDim2.fromOffset(26, 26)`, `Position = UDim2.new(1, 6, 0, -6)`, `CornerRadius = 13`, add `UITheme.applyStroke(ui.cageBadge, headerRule, 2, 0)`, `maxSize = 18`.
     - **Header Right Pills (`makeHeaderPill`) — Fix Gold Icon Overlap**:
       - `pill.Size = UDim2.fromOffset(width, 50)`.
       - When `iconId > 0`: mount `icon` (`28×28`, `ZIndex = 5`) at `AnchorPoint(0, 0.5)`, `Position = UDim2.new(0, 14, 0.5, 0)` (occupies `x = 14..42`), and set `label` at `Position = UDim2.fromOffset(48, 0)`, `Size = UDim2.new(1, -58, 1, 0)`, `maxSize = 24`, `TextXAlignment = Enum.TextXAlignment.Left` (zero overlap!).
       - When `iconId == 0`: `label` at `Position = UDim2.fromOffset(12, 0)`, `Size = UDim2.new(1, -24, 1, 0)`, `maxSize = 24`, `TextXAlignment = Enum.TextXAlignment.Center`.
       - Pill widths & container: `pills.Size = UDim2.fromOffset(520, 50)`, `pills.Position = UDim2.new(1, -76, 0.5, 0)`. `GoldPill = 200`, `DeployedPill = 224`, `PenCagesPill = 228`, `BagPill = 176`.
     - `closeButton`: `Size = UDim2.fromOffset(52, 52)`, `Position = UDim2.new(1, -12, 0.5, 0)`, icon `28×28`.

3. **Card Header Bar & Action Controls (`makeCard`, `buildBeastPage`, `buildCagePage`)**:
   - Increase `makeCard` header height from `44` to **`54px`**:
     - `title`: `Position = UDim2.fromOffset(14, 0)`, `Size = UDim2.new(1, -430, 0, 54)`, `maxSize = 22`, `Font = GothamBlack`.
     - `actions`: `AnchorPoint(1, 0.5)`, `Position = UDim2.new(1, -10, 0, 27)`, `Size = UDim2.fromOffset(410, 44)`.
     - `inset`: `Position = UDim2.fromOffset(10, 54)`, `Size = UDim2.new(1, -20, 1, -64)`.
   - Increase card header pill/button sizes (eliminates vertical squishing & mobile truncation of `Pen Lv.1 · ×1.00` and `Batch Dismantle`!):
     - `levelPill`: `Size = UDim2.fromOffset(196, 40)`, label `maxSize = 19`, `PaddingLeft/Right = 8`.
     - `autoBest`: `Size = UDim2.fromOffset(152, 42)`, `maxTextSize = 20`.
     - `beasts.sortButton`: `Size = UDim2.fromOffset(144, 42)`, `maxTextSize = 20`.
     - `beasts.batchButton`: `Size = UDim2.fromOffset(210, 42)`, `maxTextSize = 20`.
     - `cages.sortButton`: `Size = UDim2.fromOffset(152, 42)`, `maxTextSize = 20`.
   - In `apply(model)`:
     - Uppercase BOTH Beasts card titles to match Mockup 1 & Cages tab:
       - `beasts.deployed.title.Text = UITheme.sectionText(model.beasts.deployedTitle)`
       - `beasts.storage.title.Text = UITheme.sectionText(model.beasts.storageTitle)`
     - When `swapBanner` is visible: `swapBanner.Position = UDim2.fromOffset(10, 54)`, `beasts.storage.inset.Position = UDim2.fromOffset(10, 100)`, `beasts.storage.inset.Size = UDim2.new(1, -20, 1, -110)`. Otherwise `Position = UDim2.fromOffset(10, 54)`, `Size = UDim2.new(1, -20, 1, -64)`.

4. **Card Vertical Split Height (`applyLayout`)**:
   - `local bodyHeight = math.max(200, layout.modalHeight - 106)`
   - **Beasts Tab** (`chromeOverhead = 84`: `54` header + `10` bottom inset + `16` scroll pad + `4` slack):
     - `local rows = math.ceil(math.max(1, model.beasts.slotCount) / columns)`
     - `local cellHeight = layout.beastTile + 30`
     - `local wanted = 84 + rows * cellHeight + math.max(0, rows - 1) * 8`
     - `local deployedH = math.clamp(wanted, 210, math.floor(bodyHeight * 0.48))`
     - `local storageH = math.max(160, bodyHeight - deployedH - 10)`
   - **Cages Tab**:
     - `local incubatingH = math.clamp(86 + layout.incubatingSlot, 175, math.floor(bodyHeight * 0.34))`
     - `local bagH = math.max(160, bodyHeight - incubatingH - 10)`
   - In `fillBeasts`: `beasts.deployedGrid.CellSize = UDim2.fromOffset(tile, tile + 30)` and `beasts.storageGrid.CellSize = UDim2.fromOffset(tile, tile + 30)`.

5. **Beast Tiles (`addBeastTile` & `addEmptyBeast`) — Exact Mockup 1 Polish**:
   - `slot.root.Size = UDim2.new(1, 0, 1, -30)` (keeps the card frame a true 1:1 square!).
   - **Portrait Framing**:
     - `slot.iconImage.Position = UDim2.fromScale(0.5, 0.44)`
     - `slot.iconImage.Size = UDim2.fromScale(0.84, 0.84)`
     - Apply `UITheme.applyCorner(slot.iconImage, 8)` so square portraits sit with crisp rounded inner corners inside the 9-Slice frame.
   - **Compact `E` & Lock Badges (Fix oversized 30% block)**:
     - After `GradeCard.createSlot`, if `EquippedBadge` exists on `slot.root`: resize to `UDim2.fromScale(0.22, 0.22)` and add `UISizeConstraint` (`MaxSize = Vector2.new(30, 30)`, `MinSize = Vector2.new(18, 18)`), `Position = UDim2.fromScale(0.96, 0.04)`.
     - If `LockBadge` exists on `slot.root`: resize to `UDim2.fromScale(0.20, 0.20)` with `UISizeConstraint` (`MaxSize = Vector2.new(26, 26)`), positioned cleanly beside/below `EquippedBadge` (`Position = if deployed then UDim2.fromScale(0.96, 0.29) else UDim2.fromScale(0.96, 0.04)` — exact match to Mockup 1's lock under `E`!).
   - **Readable Name Scrim at Bottom of Tile**:
     - Add a subtle dark scrim Frame inside `slot.root` (`AnchorPoint(0.5, 1)`, `Position = UDim2.new(0.5, 0, 1, -4)`, `Size = UDim2.new(1, -10, 0, 24)`, `BackgroundColor3 = headerRule`, `BackgroundTransparency = 0.35`, `CornerRadius = 6`, `ZIndex = 5`), with `Caption` label inside (`maxSize = 16`, white bold, `UITheme.applyStroke(caption, headerRule, 1.5, 0)`, `ZIndex = 6`).
   - **Grade-Bordered `+Gold/s` Pill Below Tile**:
     - `pill`: `AnchorPoint(0.5, 1)`, `Position = UDim2.new(0.5, 0, 1, -1)`, `Size = UDim2.new(0.92, 0, 0, 24)`, `BackgroundColor3 = headerSlate`, `CornerRadius = 10`, add `UITheme.applyStroke(pill, UITheme.color(tile.gradeColor), 1.5, 0)` (matches Mockup 1's grade-colored outline pills!), label `maxSize = 17` gold bold.
   - `addEmptyBeast`: `slot.root.Size = UDim2.new(1, 0, 1, -30)`.

6. **Cages Tiles & Incubating Strip (`addCageTile`, `addEggSlot`, `setCountdowns`) — Exact Mockup 2 Polish**:
   - **Incubating Slots (`addEggSlot` + `setCountdowns`)**:
     - Center `eggRow` horizontally (`eggRow.HorizontalAlignment = Enum.HorizontalAlignment.Center`) so the 8-slot strip sits symmetrically on ultrawide phones and PC.
     - For occupied slots: lift icon cleanly above the bottom label (`slot.iconImage.Position = UDim2.fromScale(0.5, 0.40)`, `slot.iconImage.Size = UDim2.fromScale(0.64, 0.64)`).
     - Add a **`readyPill`** Frame inside `slot.root` (`AnchorPoint(0.5, 1)`, `Position = UDim2.new(0.5, 0, 1, -6)`, `Size = UDim2.new(0.84, 0, 0, 22)`, `BackgroundColor3 = accentEmerald`, `CornerRadius = 6`, `UITheme.applyStroke(readyPill, headerRule, 1.5, 0)`, `ZIndex = 7`, bold white `READY!` label `maxSize = 15`).
     - In `addEggSlot` and `setCountdowns`:
       - When `slot.occupied and slot.ready`: show `readyPill`, **hide** `track` (progress bar) and counting `label` (exact match to Mockup 2!).
       - When `slot.occupied and not slot.ready`: hide `readyPill`, show `track` (`height = 6`, `Position = UDim2.new(0.5, 0, 1, -5)`) and amber/white countdown `label` (`Position = UDim2.new(0.5, 0, 1, -13)`, `Size = UDim2.new(1, -8, 0, 18)`, `maxSize = 16`, `UIStroke` outline).
       - When empty: hide all three.
   - **Cage Bag Tiles (`addCageTile`)**:
     - Lift icon (`slot.iconImage.Position = UDim2.fromScale(0.5, 0.42)`, `slot.iconImage.Size = UDim2.fromScale(0.66, 0.66)`).
     - Replace bare floating grade text with a **solid grade-colored rounded pill** at the bottom (`AnchorPoint(0.5, 1)`, `Position = UDim2.new(0.5, 0, 1, -8)`, `Size = UDim2.new(0.84, 0, 0, 28)`, `BackgroundColor3 = UITheme.color(tile.gradeColor)`, `CornerRadius = 10`, `UITheme.applyStroke(gradePill, headerRule, 1.5, 0)`, `ZIndex = 6`) containing crisp white bold grade name (`maxSize = 18`, `UITheme.applyStroke(label, headerRule, 1.5, 0)`).

7. **Right Beast Inspector (`buildBeastPage` & `applyBeastInspector`) — Exact Mockup 1 Polish**:
   - **Header**:
     - `portrait`: `Size = UDim2.fromOffset(108, 108)`, `Position = UDim2.fromOffset(14, 14)`, inner `iconImage` `Size = UDim2.fromScale(0.86, 0.86)` + `CornerRadius = 8`.
     - `nameLabel`: `Position = UDim2.fromOffset(134, 12)`, `Size = UDim2.new(1, -196, 0, 38)`, `maxSize = 30`, `GothamBlack`.
     - `lockButton`: `Size = UDim2.fromOffset(46, 46)`, `Position = UDim2.new(1, -14, 0, 14)`, icon `24×24`; in `applyBeastInspector`: set variant `"Reward"` when `info.locked == true`, `"Neutral"` when unlocked, and tint unlocked icon `Color3.fromRGB(226, 232, 240)` (locked: `Color3.new(1, 1, 1)`) so the padlock is unmistakably clear!
     - **Stack `gradeChip` and `statusChip` vertically** under `nameLabel` (exact match to Mockup 1 — eliminates `"Legendar"` clipping on Mobile!):
       - `gradeChip`: `Position = UDim2.fromOffset(134, 54)`, `Size = UDim2.new(1, -196, 0, 28)` with `UISizeConstraint` (`MaxSize = Vector2.new(168, 28)`), `CornerRadius = 8`, `UIPadding(Left/Right = 10)`, `gradeLabel` `maxSize = 18`, uppercase text `string.upper(info.gradeText)`, `UIStroke` text outline.
       - `statusChip`: `Position = UDim2.fromOffset(134, 88)`, `Size = UDim2.new(1, -196, 0, 28)` with `UISizeConstraint` (`MaxSize = Vector2.new(168, 28)`), `CornerRadius = 8`, `UIPadding(Left/Right = 10)`, `statusStroke = UITheme.applyStroke(statusChip, accentEmerald, 1.5, 0)`. In `applyBeastInspector`: when `info.deployed`, `BackgroundColor3 = UITheme.color("#14532D")`, `statusStroke.Color = accentEmerald`, `statusLabel.TextColor3 = UITheme.color("#4ADE80")`; when storage, `BackgroundColor3 = UITheme.color("#1E293B")`, `statusStroke.Color = UITheme.color("#64748B")`, `statusLabel.TextColor3 = textMuted`.
   - **Income Breakdown (`PanelInset`) — Fix Icon Overlap & Left Alignment**:
     - `income`: `Position = UDim2.fromOffset(14, 134)`, `Size = UDim2.new(1, -28, 1, -218)`.
     - `incomeTitle`: `Position = UDim2.fromOffset(14, 10)`, `Size = UDim2.new(1, -28, 0, 26)`, `maxSize = 18`.
     - `list`: `Position = UDim2.fromOffset(14, 44)`, `Size = UDim2.new(1, -28, 1, -54)`, `UIListLayout.Padding = UDim.new(0, 8)`.
     - Each row (`index = 1..4`): `Size = UDim2.new(1, 0, 0, 40)`:
       - `icon`: `AnchorPoint(0, 0.5)`, `Position = UDim2.new(0, 0, 0.5, 0)`, `Size = UDim2.fromOffset(26, 26)` (occupies `x = 0..26`).
       - `label` when `row.iconId > 0`: `Position = UDim2.fromOffset(34, 0)`, `Size = UDim2.new(0.56, -34, 1, 0)`, `maxSize = 21` (zero overlap!).
       - `label` when `row.iconId == 0`: `Position = UDim2.fromOffset(0, 0)`, `Size = UDim2.new(0.52, 0, 1, 0)`, `maxSize = 21` (flush-aligned with icon left edge `x = 0`!).
       - `value`: `Position = UDim2.new(0.50, 0, 0, 0)`, `Size = UDim2.new(0.50, 0, 1, 0)`, `maxSize = 22`, `Font = GothamBlack`.
     - `compareRoot`: `Size = UDim2.new(1, 0, 0, 40)`, `compareLabel` & `compareValue` `maxSize = 18`.
   - **Footer**: `Position = UDim2.new(0, 14, 1, -14)`, `Size = UDim2.new(1, -28, 0, 56)`, `maxTextSize = 24`.

8. **Right Cage Inspector (`buildCagePage`, `fillPossible`, `applyCageInspector`) — Exact Mockup 2 Polish**:
   - **Header**:
     - `portrait`: `Size = UDim2.fromOffset(108, 108)`, `Position = UDim2.fromOffset(14, 14)`.
     - `nameLabel`: `Position = UDim2.fromOffset(134, 12)`, `Size = UDim2.new(1, -148, 0, 62)`, `maxSize = 28`, `TextWrapped = true`, `TextYAlignment = Enum.TextYAlignment.Top`.
     - `insideChip`: `Position = UDim2.fromOffset(134, 82)`, `Size = UDim2.new(1, -148, 0, 32)` *(uses full remaining width — fixes `"Legendary Beast"` clipping on Mobile!)*, `CornerRadius = 8`, `UIPadding(Left/Right = 10)`, `insideLabel` `maxSize = 17`, `string.upper(info.insideText)`, `UIStroke` text outline.
   - **Cage Details (`PanelInset`)**:
     - `details`: `Position = UDim2.fromOffset(14, 134)`, `Size = UDim2.new(1, -28, 1, -244)`.
     - `detailsTitle`: `Position = UDim2.fromOffset(14, 10)`, `Size = UDim2.new(1, -28, 0, 26)`, `maxSize = 18`.
     - `guaranteedLabel` / `guaranteedValue`: `y = 42`, `height = 36`, `maxSize = 20` (`guaranteedValue` `Font = GothamBlack`).
     - `tameLabel` / `tameValue`: `y = 82`, `height = 36`, `maxSize = 20`.
     - `possibleTitle`: `y = 130`, `height = 26`, `maxSize = 18`.
     - `possibleHost`: `Position = UDim2.fromOffset(14, 162)`, `Size = UDim2.new(1, -28, 1, -172)`, `UIListLayout.Padding = UDim.new(0, 8)`.
     - `fillPossible` rows: `height = 46`, add a `40×40` circular/rounded portrait frame (`BackgroundColor3 = UITheme.color("#1E293B")`, `CornerRadius = 20`, `1.5px` `#334155` stroke, `ClipsDescendants = true`) holding the `MonsterIconUtil` `ImageLabel` (`Size = 1,1`), `name` at `x = 50` (`maxSize = 20`, `GothamBold`), `pct` right-aligned (`width = 76`, `maxSize = 20`, `TextColor3 = textPrimary`).
   - **Footer**:
     - `placeButton`: `Position = UDim2.new(0, 14, 1, -42)`, `Size = UDim2.new(1, -28, 0, 56)`, `maxTextSize = 24`.
     - `slotsNote`: `Position = UDim2.new(0, 14, 1, -34)`, `Size = UDim2.new(1, -28, 0, 26)`, `maxSize = 18`.

9. **`signatureOf(model)`**: Include `tile.gradeId` in the storage signature and `model.layout.modalWidth`/`modalHeight` so window resizes always cleanly rebuild tile layouts.

---

### 4.3 `PenRosterController.client.luau` Updates
1. **`BeastTileModel.gradeColor`**: Pass `gradeColor = gradeHex(beast.gradeId)` inside `beastTiles(...)`.
2. **Cage Sort Label**:
   ```luau
   sortText = if state.cageSort == "NewestDesc"
       then tr(LocalizationKeys.Pen_Sort_NewestDesc)
       else tr(LocalizationKeys.Pen_Sort_GradeDesc),
   ```
3. **Pen Bonus Row Color**: In `buildBeastInspector`, set the 4th row (`Pen Bonus`) `valueColor = "#22C55E"` (emerald, matching Mockup 1).
4. **Clean Percentage Formatting**: In `buildCageInspector`, format whole percentages cleanly:
   ```luau
   local pctText = if math.abs(entry.probabilityPct - math.floor(entry.probabilityPct + 0.5)) < 0.05
       then string.format("%d%%", math.floor(entry.probabilityPct + 0.5))
       else string.format("%.1f%%", entry.probabilityPct)
   ```
5. **Symmetrical Grid Row Counts (No Orphan Empty Slots)**:
   - `storageCells`:
     ```luau
     local beastCols = math.max(1, columns.beastColumns)
     local storageCells = if #sortedStorage > 0
         then math.max(beastCols, math.ceil(#sortedStorage / beastCols) * beastCols)
         else 0
     ```
   - `bagCells`:
     ```luau
     local cageCols = math.max(1, columns.cageColumns)
     local bagCells = 0
     if #sortedCages > 0 then
         bagCells = math.min(bagMax, math.max(2, math.ceil(#sortedCages / cageCols)) * cageCols)
     end
     ```

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/PenUiRules.spec.luau` verifies:
  - PC 16:9 (`1888×980`, `isCompact = false`), ultrawide iPhone (`2305×976`, `isCompact = true`), standard phone (`1888×976`, `isCompact = true`), and compact window (`1200×700`, `isCompact = false`) all satisfy:
    - `beastColumns * beastTileSize + (beastColumns - 1) * 8 <= leftWidth - 36`
    - `8 * incubatingSlotSize + 7 * 8 <= leftWidth - 36`
    - `beastTileSize <= 176` and `incubatingSlotSize <= 132`
    - `84 + (beastTileSize + 30) <= math.floor((modalHeight - 106) * 0.48)` (1 full row + `+Gold/s` pill fits inside Deployed card without clipping!)
  - `computePossibleBeasts({ { id = 3, weight = 30 }, { id = 101, weight = 70 } })` returns `monsterId = 101` (`70%`) first and `monsterId = 3` (`30%`) second.
- [x] `PenModalView.luau` and `PenRosterController.client.luau` stay under Luau's 200 local-register limit.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content checks + all `lune` tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/PenUiRules.luau`.

## 7. Implementation Note
- `PenUiRules.computeModalColumns` subtracts a 40px inset and caps beast tiles by modal height (`<= 168`, compact still `<= 176`) and incubating slots at `132`. `computePossibleBeasts` sorts by `probabilityPct` descending, then `monsterId` ascending.
- `PenModalView` mounts tab icons on the PopButton face mover, separates gold and income icons from their labels, stacks the beast grade/status chips, and uses the mockup scrim, grade pill, and emerald `READY!` pill. `minTextSize` is 4.
- `PenRosterController` uses `LocalizationKeys.Pen_Sort_NewestDesc`, passes `gradeColor`, tints Pen Bonus `#22C55E`, prints whole percents as `70%`, and rounds storage/bag cells to full rows.
- `verify.ps1`: `PASS 674/674 (78 files)`. `luau.compile` of `PenModalView.luau` and `PenRosterController.client.luau` succeeded (under 200 locals). Server, cutscene, Excel, and `WildHunter.csv` were not changed. Studio play was not run.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-116.md and inspect both approved 16:9 mockups referenced in Section 3, then implement strictly within Scope & Files and Data Contracts.
Fix all PC & Mobile Pen Modal visual/layout issues:
1) `PenUiRules.luau`: deduct `40px` inset inner pad (prevents UIGridLayout N-1 wrapping), cap tile size by `modalHeight` (`<= 168/176px`) and `incubatingSlotSize <= 132px`, and sort `computePossibleBeasts` by `probabilityPct` descending.
2) `PenModalView.luau`: mount tab icons on `FaceMover` (`handle.button.Parent`) so `UIPadding` never shifts icons onto tab text; fix Gold pill & Income Breakdown icon overlaps and row alignment; use `84px` header / `54px` card headers / `42px` buttons / `minTextSize = 4`; uppercase Beasts section titles; compact `E` & Lock badges; add name scrim + grade-bordered `+Gold/s` pill on Beast tiles; add solid grade pill on Cage Bag tiles & solid emerald `READY!` pill on Incubating slots; stack Beast Inspector Grade/Status chips vertically & make Cage Inside chip full-width; frame `Possible Beasts` portraits.
3) `PenRosterController.client.luau`: wire `LocalizationKeys.Pen_Sort_NewestDesc`, pass `gradeColor` on beast tiles, tint Pen Bonus emerald, format integer `%` cleanly, and round `storageCells`/`bagCells` to clean full rows.
4) Update `tests/unit/PenUiRules.spec.luau` with PC/iPhone/Phone/Compact non-wrap & non-clip assertions.
Do NOT modify server files, cutscene code, EquipmentHudController, IdleHudController, GradeCard, PopButton, Excel sheets, or WildHunter.csv (Pen.Sort.NewestDesc is already synced).
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, confirm client scripts compile under 200 locals, and report changed files and test summary concisely.
```
