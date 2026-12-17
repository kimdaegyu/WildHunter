# TASK-104: Full-SafeArea 3-Column Equipment Modal, HUD Auto-Hide & EquipIcons Atlas Binding

- **Owner**: Cursor (Implementation + Roblox Studio MCP Upload) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Infra

## 1. Goal (1-2 sentences)
Refactor `EquipmentHudController.client.luau` into the finalized Full-SafeArea 3-column Equipment modal (No 3D preview, 1:1 square `EquipIconUtil` atlas sprites, Option A inline diff comparison, `[Inspector | All Stats]` toggle, `ScrollBarThickness = 0`, automatic gameplay HUD hide while open) and upload `EquipIconsAtlas_1.png` via Roblox Studio MCP to bind its AssetId in `EquipIconsPages.luau`.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Core/Atlases/EquipIconsPages.luau` *(populate `[1] = <UploadedAssetId>` after uploading `assets/atlases/EquipIcons/pages/EquipIconsAtlas_1.png` via Roblox Studio MCP)*
- `src/StarterPlayer/StarterPlayerScripts/Client/EquipmentHudController.client.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau` *(hide non-TopBar HUD when `FullSafeModalOpen` attribute is `true`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau` *(hide Diablo Action HUD & `TouchCombatPad` when `FullSafeModalOpen` attribute is `true`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau` *(hide non-TopBar dungeon HUD elements when `FullSafeModalOpen` attribute is `true`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/PenRosterController.client.luau` *(optional sync if overlapping modal opens)*

### Out of Scope (Do NOT touch)
- Pure rules under `src/ReplicatedStorage/Shared/Rules/` — completed in `TASK-102` & `TASK-103`.
- Server combat, DataStore, or Excel tables.
- Roblox native TopBar (`TopbarSafeInsets` Settings button MUST stay visible at all times).

## 3. Reference (Optional — KDS Reuse)
- Visual & layout SSOT: `docs/UI_GUIDELINES.md` (Section 2 `Full-SafeArea Modal` & Section 6 Style 1 tokens).
- Icon registry already built: `src/ReplicatedStorage/Core/EquipIconUtil.luau` + `src/ReplicatedStorage/Core/Atlases/EquipIconsSlots.luau` (all 28 IDs `1001..1004`, `2001..2008`, `2101..2108`, `3001..3008` packed into `assets/atlases/EquipIcons/pages/EquipIconsAtlas_1.png`).

## 4. Specification & Data Contracts

### 4.1 Step 1 — Roblox Studio MCP Atlas Upload
1. Upload `assets/atlases/EquipIcons/pages/EquipIconsAtlas_1.png` to Roblox via Studio MCP (`upload_image`) or place asset pipeline.
2. Record the returned numeric AssetId in `src/ReplicatedStorage/Core/Atlases/EquipIconsPages.luau`:
   ```luau
   local Pages: { [number]: number } = {
       [1] = <UPLOADED_ASSET_ID>,
   }
   ```
3. Keep `EquipIconUtil.applyIcon(imageLabel, templateId)` graceful if AssetId is temporarily `0` in offline tests (fallback tint/glyph without runtime errors).

### 4.2 Step 2 — Full-SafeArea HUD Auto-Hide Contract
- Single lightweight Player Attribute on `Players.LocalPlayer`:
  - Attribute name: `"FullSafeModalOpen"` (`boolean`).
- When `EquipmentHudController` opens the `Gear` / `Craft` / `Skills` modal:
  - Set `localPlayer:SetAttribute("FullSafeModalOpen", true)`.
  - On close (Close `X` button, ESC/toggle button, or respawn cleanup): set `localPlayer:SetAttribute("FullSafeModalOpen", false)`.
- Every persistent HUD controller (`IdleHudController`, `CombatController`, `DungeonHudController`, plus `EquipmentHudController`'s own left rail):
  - Subscribe to `localPlayer:GetAttributeChangedSignal("FullSafeModalOpen")`.
  - When `true`, hide persistent HUD containers (Left Rail, Right Beasts/CageBag, Bottom-Left Currency, Bottom-Center Diablo HUD, Mobile `TouchCombatPad`).
  - When `false`, restore normal visibility based on each controller's existing state (Lobby vs Dungeon, `InputMode.get()`).
  - **NEVER** hide the Top-Left `TopbarSafeInsets` Settings gear button.

### 4.3 Step 3 — Full-SafeArea 3-Column `Gear` Modal Layout (`EquipmentHudController.client.luau`)
- Mount modal inside `ResponsiveCanvas` (`ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets`) and recompute column widths/bag grid columns live on viewport/input-mode changes via `ResponsiveUiRules.computeFullSafeModalLayout(virtualW, virtualH, InputMode.get() == "Touch")`.
- **Top Header Bar** (`height = layout.headerHeight`):
  - Left: 3 Pop 3D tabs (`Equipment` Emerald / `Craft` Cyan / `Skills` Gold).
  - Right: Gold pill (`BigNumberRules.format`), Bag capacity pill (`#items / 200`), and Crimson Pop `X` close button.
- **Column 1 — Left (`width = layout.leftColWidth`) — `EQUIPPED 14-SLOT BOARD` (No 3D Preview)**:
  1. **Weapon Hero Card**: Wide card with 1:1 `UIAspectRatioConstraint` weapon icon (`EquipIconUtil`), grade badge, name, `ATK`, and active Weapon Mastery %.
  2. **Armor 8-Part Grid (`4×2`)**: 8 slots (`Head`, `Shoulder`, `Torso`, `Bracers`, `Hands`, `Belt`, `Legs`, `Feet`), each enforcing **`UIAspectRatioConstraint (1.0)`**, 5-grade border glow (`UIThemeTokens.getGradeStyle`), top-left set code chip (`BH` / `AW`), and lock icon.
  3. **Active Set Bonus Strip**: Displays active set counts (`Ash Wyvern X/4`, `Bone Hunter X/4`). Clicking a set chip toggles pulse/gold border highlight on all equipped armor pieces belonging to that `setId`.
  4. **Accessories 5-Slot Rail (`5×1`)**: `Necklace`, `Earring`, `RingL`, `RingR`, `Charm` — each enforcing **`UIAspectRatioConstraint (1.0)`**. Empty `Charm` slot shows `LocalizationKeys.Equip_Label_CharmShopOnly` hint.
- **Column 2 — Center (`width = layout.centerColWidth`) — `TOTAL STATS` & Dual-View Lower Pane**:
  1. **Top Fixed Card (`TOTAL STATS`)**:
     - Header with segmented toggle pill: **`[Inspector]`** (`Equip.Tab.Inspector`) | **`[All Stats]`** (`Equip.Tab.AllStats`).
     - Always-visible 2×2 Continuous Stat chips: `ATK`, `CRIT` (80% Cap tint), `MAX HP`, `DEF` (`-XX% DMG`).
  2. **Lower Pane — `Inspector` Mode (Default, Option A Inline Diff)**:
     - Clicking any equipped slot or bag item automatically switches to `Inspector` mode.
     - Displays item 1:1 icon, grade/tier/slot, Lock toggle (`🔒`), and (when selecting a `Ring` from bag) small `[vs Ring L | vs Ring R]` toggle chips.
     - Renders `EquipmentUiRules.computeInlineDiff(...)` rows inside a `ScrollingFrame` with **`ScrollBarThickness = 0`**: fixed stats (gold), continuous deltas (`▲` green / `▼` red), staged level transitions (`Lv.4 -> Lv.5 ★MAX` or `+1 EXCESS` red), and set-count change lines (`Equip.Compare.SetChange`).
     - Bottom Pop 3D CTA buttons: `Equip` (Emerald) & `Dismantle` (Crimson, disabled when equipped or locked).
  3. **Lower Pane — `All Stats` Mode**:
     - Header: `Staged Skills` + gold `MAX PERK` legend badge.
     - `ScrollingFrame` with **`ScrollBarThickness = 0`** (`AutomaticCanvasSize = Y`), rendering all 8 staged skills (`Focus`, `MoveSpeed`, `EvadeDistance`, `EnergyGain`, `SkillHealBonus`, `EnclosureGoldRate`, `DummyMasteryRate`, `MythicDropDouble`) using `layout.stagedRowHeight`, `layout.stagedTitleSize`, and `layout.stagedDescSize` (so mobile displays 4–5 large readable rows per viewport without squishing).
     - Each row shows level pips (`■`/`□`), `MAX` gold badge or `+N EXCESS` crimson badge, and effect/perk text.
     - Bottom compact `SETS` summary bar.
- **Column 3 — Right (`width = layout.rightColWidth`, Fluid Flex-Fill) — `INVENTORY BAG`**:
  - Top bar: Filter pills (`All` / `Weapon` / `Armor` / `Accessory`) + `Grade ↓` sort chip.
  - High-density square icon tile `ScrollingFrame` with **`ScrollBarThickness = 0`** and `UIGridLayout` driven by `layout.bagColumns` (3 on Tablet, 4 on PC, 5–6 on 20:9 Mobile) and `UDim2.fromOffset(layout.bagTileSize, layout.bagTileSize)` + **`UIAspectRatioConstraint (1.0)`**.
  - Add a subtle bottom dark fade `Frame` (`UIGradient` transparent -> `#0F172A`, `Active = false`) at the bottom inner edge of the bag container to visually indicate scrollability without a scrollbar.
  - Each tile shows: 1:1 `EquipIconUtil` icon, 5-grade border glow, top-left set code chip (armor), top-right `E` (equipped) or `🔒` (locked) badge, and white selection ring when inspected.
  - Bottom Pop 3D utility buttons: `Auto Best` (Reward Gold — invokes `EquipmentUiRules.pickBestLoadoutUids` and sends equip actions for improved slots) + `Batch Dismantle` (Crimson — existing batch Common/Rare dismantle action).
- **Localization & Typography**:
  - Zero hardcoded player-facing strings; use `LocalizationKeys` (including the 14 newly synced keys from `WildHunter.csv`) and `ResponsiveCanvas.fitText(label, maxDesignSize, 8)` with `AutoLocalize = false`.
  - Keep `Craft` and `Skills` tabs mounted cleanly inside the same Full-SafeArea shell frame so switching tabs never jumps window size.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `EquipIconsPages.luau` contains the live uploaded Roblox AssetId for Page 1 (`EquipIconsAtlas_1.png`).
- [ ] Every gear slot and inventory tile in `EquipmentHudController.client.luau` uses `UIAspectRatioConstraint` (`1.0`) and `EquipIconUtil`.
- [ ] Every `ScrollingFrame` in `EquipmentHudController.client.luau` sets `ScrollBarThickness = 0`.
- [ ] `FullSafeModalOpen` attribute toggles HUD visibility cleanly across `IdleHudController`, `CombatController`, `DungeonHudController`, and `EquipmentHudController` without touching `TopbarSafeInsets`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + Excel/Localization checks + all `lune` tests).

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-104.md and implement strictly within its Scope & Files and Data Contracts.
First upload `assets/atlases/EquipIcons/pages/EquipIconsAtlas_1.png` via Roblox Studio MCP and record its AssetId in `src/ReplicatedStorage/Core/Atlases/EquipIconsPages.luau`, then implement the Full-SafeArea 3-column Equipment UI and `FullSafeModalOpen` HUD auto-hide across the listed client controllers.
Do NOT modify anything listed under Out of Scope (no Shared/Rules or Server files).
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files, uploaded AssetId, and test summary concisely.
```

## 7. Implementation Result
- **Date**: 2026-12-17
- **Model**: Grok 4.7 High
- **verify.ps1**: `PASS 629/629 (75 files)`
- Uploaded `EquipIconsAtlas_1.png` via Studio MCP. `EquipIconsPages.luau` page 1 is AssetId `129371615818049`.
- Equipment modal uses `ResponsiveUiRules.computeFullSafeModalLayout` inside `ResponsiveCanvas` (`DeviceSafeInsets`). Gear / Craft / Skills stay in that shell. Slots and bag tiles use `UIAspectRatioConstraint` 1.0 and `EquipIconUtil.apply`. Every `ScrollingFrame` in the equipment controller has `ScrollBarThickness = 0`.
- `Players.LocalPlayer.FullSafeModalOpen` hides the equipment rail, idle currency/bag/carry/banner, Diablo bar, touch combat pad, shield and shrine chips, and non-topbar dungeon HUD. The beasts button hides and an open roster closes. The Settings top bar is unchanged. Shared rules and server files were not edited.
