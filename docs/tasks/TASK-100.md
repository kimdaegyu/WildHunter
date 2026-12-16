# TASK-100: HUD Polish — TopBar Alignment, Unified Diablo Frame, Living Gauge Animations, 120% Icon Scale, CoreGui Health Removal & Mobile Parity

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Infra

## 1. Goal (1-2 sentences)
Polish WildHunter's live PC and Mobile HUD across all 6 playtest findings: align the TopBar Settings gear flush with Roblox's native TopBar buttons, wrap the Diablo bottom HUD in a unified Deep Slate rounded housing frame, upgrade HP/EXP/Energy gauge transitions with eased liquid meniscus/trail animations, enlarge all non-Settings/non-Beasts HUD icons to 120%, disable Roblox's duplicate top-right Health bar, and fix all Mobile safe-area/text/touch-button overlaps so Mobile matches PC cleanly.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau` (update `EQUIPMENT_HUD.leftRailWidth = 252`, `COMBAT_HUD` unified frame sizes, and keep `computeBottomLeftStatsRect` aligned to left margin `x = 24` on Mobile `Touch` for PC parity while staying clear of the compact Diablo orb)
- `src/ReplicatedStorage/Shared/Rules/DiabloHudRules.luau` (add pure helpers: `stepExpSmooth`, `computeLiquidChordWidthRatio`, `computeLiquidWaveOffset`, `computeTopbarSafeMarginY` for mobile safe top-left Dungeon `Return to Lobby` clearance)
- `tests/unit/ResponsiveUiRules.spec.luau` & `tests/unit/DiabloHudRules.spec.luau` (verify updated layouts & pure gauge/safe-inset math)
- `src/StarterPlayer/StarterPlayerScripts/Client/SettingsController.client.luau` (align `SettingsGear` vertically flush with Roblox native TopBar buttons)
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau` (position `Return to Lobby` / `OpenParty` dynamically below `GuiService.TopbarInset.Max.Y` converted to virtual design px so it never overlaps `[Roblox]` on Mobile)
- `src/StarterPlayer/StarterPlayerScripts/Client/EquipmentHudController.client.luau` (120% left-rail icons `36 -> 44`, fix Mobile `"Equi"`/`"Skill"` truncation by using `minTextSize = 8` + `leftRailWidth = 252`)
- `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau` (120% bottom-left stat icons `44 -> 52`, keep clean left alignment matching PC on Mobile)
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/Components/DiabloHudBar.luau` (add unified Deep Slate rounded housing frame behind EXP + Skill slots / Mobile bridge; upgrade HP, Hunter EXP, and Energy gauges with `RenderStepped` exponential easing, HP damage trail ghost, animated circular liquid meniscus shimmer + chord-width highlight, low-HP & full-Energy pulses, Level-Up badge punch; enlarge Skill/PVP icons to 120%)
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau` (disable Roblox default top-right `CoreGuiType.Health` bar; enlarge Mobile `TouchCombatPad` icons to 120%; make touch buttons clean icon-only circles with `.Text = ""` + hidden text stroke so `"Atta/ck"` / `"Sk"` / `"Sp"` ghost outlines vanish completely; set `minTextSize = 8` on touch cooldown/lock badges)

### Out of Scope (Do NOT touch)
- Do NOT modify `ItemDataSheet.xlsx`, `assets/atlases/*`, `HudIconsSlots.luau`, or `HudIconsPages.luau` (no new external textures required; the unified bottom housing frame and liquid meniscus shimmer are 100% razor-sharp Roblox-native UI).
- Do NOT resize the Top-Left `Settings` gear icon or Mid-Right `Beasts` paw button (user explicitly excluded those two from the 120% icon scale-up).
- Do NOT touch any `ServerScriptService/` modules, combat damage math, or DataStore schemas.

## 3. Reference
- Updated guidelines: `docs/UI_GUIDELINES.md` Sections 2, 3 (`MinTextSize` mobile rule & `CoreGuiType.Health`), 5, and 6.3.
- Approved concept mockups: `hud_concept_pc_1080p` (unified dark rounded bottom housing frame connecting the two orbs) and `hud_concept_mobile_option_b` (clean icon-only circular touch pad buttons + PC-like left alignment).

## 4. Specification & Data Contracts

### 4.1 Pure Helpers in `DiabloHudRules.luau`
Add 4 pure functions (zero Roblox globals):
1. `DiabloHudRules.stepExpSmooth(current: number, target: number, dt: number, speed: number): number`
   - Exponentially eased interpolation: `alpha = 1 - math.exp(-math.max(0, dt) * math.max(0, speed))`; snaps directly to `target` when `math.abs(target - current) <= 0.001` or `dt <= 0` returns `current`. Clamps non-finite inputs safely.
2. `DiabloHudRules.computeLiquidChordWidthRatio(fillRatio: number): number`
   - Given vertical fill `r` in `[0, 1]` of a unit circle, returns the normalized chord width at height `r`: `2 * math.sqrt(math.max(0, r * (1 - r)))` (returns `0` at `r <= 0.02` or `r >= 0.98`, peaks at `1.0` at `r = 0.5`). Used to size the glowing horizontal meniscus highlight strip so it stays strictly inside the circular orb at every fill level!
3. `DiabloHudRules.computeLiquidWaveOffset(fillRatio: number, timeSec: number): number`
   - Returns `0` when `fillRatio <= 0.04` or `fillRatio >= 0.96`; otherwise returns `math.sin(timeSec * 3.2) * 0.009` clamped so `fillRatio + offset` stays strictly in `[0.02, 0.98]` (adds organic subtle breathing/sloshing life to partial orbs!).
4. `DiabloHudRules.computeSafeTopbarDesignY(topbarBottomScreenPx: number, canvasScale: number, minDesignY: number, padPx: number?): number`
   - Converts Roblox `GuiService.TopbarInset.Max.Y` into `1920×1080` virtual design pixels:
     - `safeScale = if canvasScale > 0.05 then canvasScale else 1`
     - `computed = math.ceil((math.max(0, topbarBottomScreenPx) + (padPx or 10)) / safeScale)`
     - returns `math.max(minDesignY, computed)`.
   - Example: on iPhone (`scale = 0.361`, `topbarBottomScreenPx = 58`), returns `math.ceil(68 / 0.361) = 189` design px (`68px` screen px — cleanly below `[Roblox]`!). On PC 1080p (`scale = 1.0`, `topbarBottomScreenPx = 58`), returns `max(78, 68) = 78` design px.

### 4.2 Item 1 — `SettingsController.client.luau` (Flush Height with Roblox TopBar Icons)
- Roblox's native TopBar buttons (`[Roblox]`, `[= Chat]`) are `44×44` circular buttons **bottom-aligned** inside the `58px`-tall TopBar (`2px` bottom inset -> `y = 12..56`, NOT vertically centered at `y = 7..51`).
- Update `layoutGear()` in `SettingsController.client.luau`:
  - When `topbarGui.AbsoluteSize.Y > 0 and topbarGui.AbsoluteSize.Y <= 96`:
    - `gearButton.AnchorPoint = Vector2.new(0, 1)`
    - `gearButton.Position = UDim2.new(0, 8, 1, -2)` (bottom-aligned flush with `[Roblox]` & `[= Chat]` on BOTH PC and Mobile!).
  - Fallback (`height > 96`):
    - `local inset = GuiService.TopbarInset`
    - `local bottomY = if inset.Max.Y >= 44 then inset.Max.Y else 58`
    - `gearButton.AnchorPoint = Vector2.new(0, 0)`
    - `gearButton.Position = UDim2.fromOffset(math.max(inset.Min.X, 168) + 8, bottomY - 44 - 2)`.
- Keep `Settings` icon size unchanged (`30×30` inside `44×44` circle, per user instruction).

### 4.3 Item 2 — `DiabloHudBar.luau` Unified Deep Slate Rounded Housing Frame
- Add a clean, cohesive **Housing Backdrop Frame (`HousingPanel`)** behind the center bridge (`ZIndex = 1`, orbs sit cleanly on top at `ZIndex = 3+` overlapping the housing's left & right edges just like `hud_concept_pc_1080p`):
  - **Style**: `BackgroundColor3 = UITheme.color(UIThemeTokens.COLORS.SurfacePanel)` (`#141B2D`), **`BackgroundTransparency = 0.14`**, subtle vertical gradient (`SurfacePanelTop -> SurfacePanel`), `UICorner(0, 22)` rounded ends, `UIStroke` outer `#090D16` (`3px`), plus inner rim `Frame` (`#334155`, `2px`, `BackgroundTransparency = 1`, `UICorner(0, 20)`).
  - **PC (`Keyboard` / `Gamepad`) Geometry**: Spans from the horizontal center of the Left HP Orb (`x = PC_ORB * 0.5`) to the horizontal center of the Right Energy Orb (`w = pcBarWidth - PC_ORB`), height `124px`, vertically aligned with the bottom of the skill slots so the Level diamond, 10-segment EXP bar, and all 4 skill slots sit cleanly framed inside one unified rounded bar!
  - **Mobile (`Touch` Option B) Geometry**: Compact rounded pill bridge (`x = TOUCH_ORB * 0.5`, `w = touchBarWidth - TOUCH_ORB`, height `54px`, centered vertically between the two `124×124` orbs) framing the Level diamond + 10-segment EXP bar cleanly so Mobile feels equally finished and cohesive!

### 4.4 Item 3 — Living Eased Gauge Animations (`DiabloHudBar.luau`)
Connect one single lightweight `RunService.RenderStepped` loop inside `DiabloHudBar.create(...)` (disconnected cleanly in `destroy()`):
1. **HP Orb (`Health`)**:
   - Store `hpTarget` (`0..1`), `hpVisual` (smoothed via `stepExpSmooth(hpVisual, hpTarget, dt, 12)`), and `hpTrail` (holds for `0.28s` after HP drops, then eases down via `stepExpSmooth(hpTrail, hpTarget, dt, 4.5)`).
   - Render a subtle bright-rose/white **damage-trail layer** (`ZIndex = 2.5` behind main liquid, `BackgroundTransparency = 0.35`, using the same circular `UIGradient.Transparency` mask at `hpTrail`) so taking boss hits gives crisp, high-impact visual feedback!
   - Render a **soft glowing meniscus highlight strip** (`Meniscus`, `Height = 4px`, `UICorner(1, 0)`, bright `#FECACA` with horizontal fade `UIGradient`) positioned dynamically at `y = 1 - displayRatio`, `width = orbInnerW * DiabloHudRules.computeLiquidChordWidthRatio(displayRatio)` where `displayRatio = math.clamp(hpVisual + DiabloHudRules.computeLiquidWaveOffset(hpVisual, elapsed), 0, 1)`.
   - Soften the liquid `UIGradient` transition slightly (wider soft feather `±0.025` inside `computeOrbMaskTransition` or in `applyLiquidFill`) so the liquid edge looks glossy and organic rather than razor-aliased.
   - When `hpTarget > 0 and hpTarget < 0.30`: gently pulse the HP orb outer stroke between `#090D16` and `#EF4444` (`sin(t * 6)`).
2. **Special Energy Orb (`Energy`)**:
   - Smoothly ease `energyVisual` toward `energyTarget` (`speed = 11`) with the same organic wave offset + glowing weapon-tinted meniscus highlight strip (`palette.top` tint, chord-width scaled!).
   - When `energyTarget >= 0.999` (Full Gauge): smoothly pulse the Energy Orb outer glow stroke & `Special (Q)` border (`0.5 + 0.5 * sin(t * 5)`).
3. **Hunter EXP 10-Segment Bar**:
   - Smoothly ease `expVisual` toward `expTarget` (`speed = 8`); if `hunterLevel` increases from a previous valid level, play a crisp `0.25s` scale punch (`1.0 -> 1.24 -> 1.0` via `UIScale` tween) + brief golden glow on the diamond Level badge!
   - Render a bright `3px` white-gold leading-edge highlight tip at the active fill boundary of the partially filled segment so EXP gain looks crisp and rewarding.

### 4.5 Item 4 — 120% Icon Scale-Up (Excluding Settings Gear & Beasts Paw)
Enlarge icon sizes across all non-Settings/non-Beasts HUD widgets to ~120% of current dimensions:
- **`EquipmentHudController.client.luau`** (Left-Middle `Equipment`, `Craft`, `Skills`): `36×36` -> **`44×44`** (`PaddingLeft = 58`, `leftRailWidth = 252`).
- **`IdleHudController.client.luau`** (Bottom-Left `FriendBonus`, `WeaponMastery`, `Gold`): `44×44` -> **`52×52`** (row height `54`, `BottomLeftStats` height `178`).
- **`DiabloHudBar.luau`**:
  - `Q / E / R / Shift` skill icons: `56×56` -> **`68×68`** inside `80×80` slots (keycap pill cleanly tucked at bottom edge so it doesn't obscure the icon).
  - Lobby `PVP` icon (`9013`): `28×28` -> **`34×34`** inside `52×52` PC / `48×48` Touch circle.
- **`CombatController.client.luau`** (Mobile `TouchCombatPad` 6 buttons): scale icons by 120% (`~72%` of button diameter, e.g., `Attack` `84×84`, `Jump`/`Dodge` `64×64`, `Special` `62×62`, `Skill1`/`Skill2` `58×58`).
- **Keep unchanged**: `SettingsGear` icon (`30×30` inside `44×44`) and Mid-Right `Beasts` paw button (`64×64` inside `88×88`).

### 4.6 Item 5 — Remove Roblox Built-In Top-Right Health Bar (`CombatController.client.luau`)
- In `CombatController.client.luau` startup, disable Roblox's default CoreGui Health bar cleanly (since the Diablo Red HP Orb replaces it in both Lobby and Dungeon):
  ```luau
  task.spawn(function()
      for _ = 1, 10 do
          local ok = pcall(function()
              StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
          end)
          if ok then
              break
          end
          task.wait(0.25)
      end
  end)
  ```

### 4.7 Item 6 — Mobile Safe-Area Alignment, Font Sizing & PC Parity
1. **Dungeon `Return to Lobby` & `OpenParty` Safe TopBar Clearance (`DungeonHudController.client.luau`)**:
   - Connect to `canvas.onResized` and `GuiService:GetPropertyChangedSignal("TopbarInset")` and position `menuButton`, `openPartyButton`, and `partyOpenBadge` at `y = DiabloHudRules.computeSafeTopbarDesignY(GuiService.TopbarInset.Max.Y, canvas.getMetrics().scale, hud.topLeftMarginY, 10)` so they ALWAYS render cleanly below `[Roblox] [=] [Chat] [⚙]` on Mobile phones and PC alike!
2. **Fix Mobile Text Truncation (`EquipmentHudController.client.luau`, `DungeonHudController.client.luau`, `CombatController.client.luau`)**:
   - Because Roblox evaluates `UITextSizeConstraint.MinTextSize` in final screen pixels, change `minTextSize` from `20` to **`8`** on `Equipment` / `Craft` / `Skills` rail buttons, `Return to Lobby` / `OpenParty`, and Mobile `TouchCombatPad` lock (`Lv.X`) / cooldown labels so `TextScaled` fits every English & Korean label cleanly on `~0.36×` phone screens without truncating (`"Equipment"`, `"Craft"`, `"Skills"` render in full!).
3. **Clean Icon-Only Circular `TouchCombatPad` Buttons (`CombatController.client.luau`)**:
   - When `HudIconUtil.applyIcon(...)` succeeds on any of the 6 `TouchCombatPad` buttons:
     - Set `handle:setText("")` (do NOT overwrite with localized button text in `updateHud`!) and set the button's text `UIStroke.Transparency = 1` so ZERO ghost outlined text (`"Atta/ck"`, `"Sk"`, `"Sp"`) ever appears over the icons!
     - Apply `UICorner(1, 0)` (circular shape) to the `TouchCombatPad` button face/root/lip so the right-thumb radial pad matches our approved Mobile Option B mockup cleanly.
4. **Mobile Bottom-Left Stats Alignment (`ResponsiveUiRules.luau` + `IdleHudController.client.luau`)**:
   - Keep `computeBottomLeftStatsRect(metrics, isTouchMode)` aligned to `x = LAYOUT.edgeMargin` (`24`, matching PC and aligned vertically with `Equipment`/`Craft`/`Skills` inside `DeviceSafeInsets` which already clears the iPhone notch!). Update `ResponsiveUiRules.spec.luau` so `BottomLeftStats` (`Active = false`) is verified clear of `LeftMenuRail` and the compact Mobile Diablo HP orb on all 10 device profiles.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/DiabloHudRules.spec.luau` covers `stepExpSmooth`, `computeLiquidChordWidthRatio`, `computeLiquidWaveOffset`, and `computeSafeTopbarDesignY` (including iPhone `scale = 0.361` and PC `scale = 1.0`).
- [x] `tests/unit/ResponsiveUiRules.spec.luau` passes zero-overlap & inside-canvas assertions across all 10 devices for both `"Keyboard"` and `"Touch"` with updated `leftRailWidth = 252`, `pcBarWidth = 780`, `touchBarWidth = 540`, and left-aligned `BottomLeftStats`.
- [x] `StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)` is present in `CombatController.client.luau`.
- [x] Zero `minTextSize = 20` on `Equipment`/`Craft`/`Skills` rail buttons or Mobile `TouchCombatPad` badges.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content-check + `lune`).

## 7. Completion Note
Settings gear is bottom-aligned in the top bar. The Diablo bar has a Deep Slate housing frame, eased HP/EXP/Energy fills, a damage trail, and a chord-width meniscus. Non-gear/non-paw icons are 120% larger. Mobile touch buttons are icon-only circles. Core health is hidden from inside `Hud.updateHud` so `CombatController` gains no new top-level locals. `verify.ps1`: `PASS 621/621 (75 files)`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-100.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT edit .xlsx files, assets/atlases/*, HudIconsSlots.luau, or HudIconsPages.luau, and do NOT resize the Top-Left Settings gear or Mid-Right Beasts paw icons.
Pay attention to Luau's 200 local-register limit in CombatController.client.luau.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
