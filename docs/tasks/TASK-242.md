# TASK-242: Modal Signature Themes, Protruding 3D Header Icons, Pattern Backdrops & High-Contrast Tabs

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (1143/1143 tests, verify.ps1 exit 0)
- **Pillar**: Infra
- **Depends On**: `TASK-238`, `TASK-240` (works cleanly with native fallback even if `TASK-240` overlays still have `assetId == 0`)

## 1. Goal (1-2 sentences)
Give every major WildHunter modal (`Equipment/Skills`, `Beasts/Cages`, `Dungeon Floor Selector`, `Settings`) a distinct **Deep Slate Action Pop v2** visual identity: per-screen vibrant gradient header with tiled diagonal gloss stripe, top-left protruding 3D header icon, subtle patterned modal backdrop, crisper inner-card rim contrast, and chunky color-coded active/inactive tabs.

## 2. Scope & Files
### Create / Modify
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/UITheme.luau` (add `applyModalOverlays(window, header, themeKey)` helper mounting optional `HeaderStripe` tile + `ModalPattern` tile + `mountHeaderIcon(header, iconId)`)
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/Components/ModalShell.luau` (support optional `headerIconId: number?` protruding at top-left + apply `UITheme.applyModalOverlays` + ensure `window.ClipsDescendants = false` on outer wrapper so protruding icon is not clipped!)
- `src/StarterPlayer/StarterPlayerScripts/Client/EquipmentHudController.client.luau` (switch header theme dynamically between `"Gear"` and `"Skills"`, mount protruding `Equipment`/`Skills` 3D header icon, mount subtle `ModalPattern` on `shellWindow`, style active vs inactive tab buttons with bright rim highlight + scale pop)
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/PenModalView.luau` (switch header theme dynamically between `"Beasts"` and `"Cages"`, mount protruding `Beasts`/`UiCageTab` 3D header icon, mount subtle `ModalPattern`, boost card vs inset contrast with subtle top specular rim lines)
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau` (pass `themeKey = "Dungeon"` and `headerIconId = HudIconUtil.Ids.SkillSpecial` to floor selector `ModalShell`)
- `src/StarterPlayer/StarterPlayerScripts/Client/SettingsController.client.luau` (pass `themeKey = "Settings"` and `headerIconId = HudIconUtil.Ids.Settings` to Settings `ModalShell`)

### Out of Scope (Do NOT touch)
- `ResponsiveUiRules.luau` modal dimensions / safe-area calculations (`modalTop`, `modalWidth`, `modalHeight`)
- `SkillTreeView.luau` graph node topology/edge math
- Equipment/Pen/Dungeon server logic or Remote contracts
- `UIThemeTokens.luau` base token values

## 3. Reference (Optional — KDS Reuse)
- None.

## 4. Specification & Data Contracts

### 4.1 `UITheme.luau` Overlay & Protruding Icon Helpers
```luau
export type ModalOverlayHandle = {
	setTheme: (self: ModalOverlayHandle, themeKey: UIThemeTokens.ModalThemeKey) -> (),
	setIcon: (self: ModalOverlayHandle, iconId: number?) -> (),
	destroy: (self: ModalOverlayHandle) -> (),
}

function UITheme.attachModalChrome(
	window: GuiObject,
	header: GuiObject,
	themeKey: UIThemeTokens.ModalThemeKey,
	iconId: number?
): ModalOverlayHandle
```
- **Header Diagonal Gloss Stripe**:
  - Clips inside `header` (`ClipsDescendants = true` on an inner `StripeClip` frame matching `header` corner radius).
  - If `UiSkinAssets.get("HeaderStripe")` has a valid `image`, renders `ImageLabel` with `ScaleType = Enum.ScaleType.Tile`, `TileSize = UDim2.fromOffset(64, 64)`, `ImageColor3 = UITheme.color(theme.stripeHex)`, `ImageTransparency = theme.stripeTransparency`, `ZIndex = 2`.
  - Fallback when `HeaderStripe` is not uploaded (`nil`): renders a clean top gloss bar (`UITheme.applyGlossOverlay`) so it still pops without blank boxes.
- **Modal Body Pattern**:
  - If `UiSkinAssets.get("ModalPattern")` has a valid `image`, mounts a subtle tiled `ImageLabel` inside `window` (`ScaleType = Enum.ScaleType.Tile`, `TileSize = UDim2.fromOffset(96, 96)`, `ImageTransparency = 0.94`, `ZIndex = 1`, `Active = false`).
- **Top-Left Protruding 3D Header Icon**:
  - Mounted on `window` (with `window.ClipsDescendants = false` on the outer shell, keeping `ClipsDescendants = true` on an inner background container if needed so corners stay rounded!).
  - Size `84×84`, `AnchorPoint = Vector2.new(0.25, 0.35)`, `Position = UDim2.fromOffset(6, 4)`, `Rotation = -6` (subtle playful tilt like `SampleUI.mp4` `00:08`/`00:12`), `ZIndex = 12`, `Active = false`.
  - Populates via `HudIconUtil.applyIcon(icon, iconId)`; hides cleanly if `iconId == nil` or icon fails to apply.
  - Shifts header title / tab strip left margin by `+68px` whenever an icon is active so text NEVER overlaps the icon!
- **High-Contrast Card Specular Rim**:
  - Add helper `UITheme.applyTopHighlightRim(card: GuiObject, colorHex: string?, transparency: number?)` creating a `2px`-tall translucent bright rim (`#64748B` or theme accent at `Transparency = 0.55`) along the top inner edge of `PanelCard` containers so cards clearly pop off the `#141B2D` modal backdrop.

### 4.2 Per-Modal Theme Wiring
1. **`EquipmentHudController`**:
   - On tab switch (`Gear` ↔ `Skills`): call `modalChrome:setTheme(if activeTab == "Skills" then "Skills" else "Gear")` and `modalChrome:setIcon(if activeTab == "Skills" then HudIconUtil.Ids.Skills else HudIconUtil.Ids.Equipment)`.
   - Active tab button gets crisp white/accent top rim (`UIStroke` `2px`) and full brightness; inactive tab button uses `setDimmed(true)` + slightly recessed Y offset (`+2px`).
2. **`PenModalView`**:
   - On tab switch (`Beasts` ↔ `Cages`): call `modalChrome:setTheme(if tab == "Cages" then "Cages" else "Beasts")` and `modalChrome:setIcon(if tab == "Cages" then HudIconUtil.Ids.UiCageTab else HudIconUtil.Ids.Beasts)`.
   - Apply `UITheme.applyTopHighlightRim` to `Deployed`, `Tamed Storage`, `Incubating`, `Cage Bag`, and right-side `Inspector` cards.
3. **`DungeonHudController` & `SettingsController`**:
   - Pass `themeKey` and `headerIconId` into `ModalShell.create(...)`.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] All modals keep exact safe-area top clearance (protruding icon does not overlap Roblox TopBar `GuiService:GetGuiInset().Y` — clamp `AnchorPoint`/`Position` inside safe clearance when `modalTop` is tight).
- [ ] All `ModalOverlayHandle` instances are destroyed cleanly when their parent modal is destroyed.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-242.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter UI -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-242.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
