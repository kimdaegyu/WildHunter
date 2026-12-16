# TASK-099: Wire HudIcons Atlas Sprites & Fix Live HUD Visual Bugs (TopBar Gear, Circular Orb Clip, PVP Bounds)

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Infra

## 1. Goal (1-2 sentences)
Create `ReplicatedStorage.Core.HudIconUtil` to wire the newly packed 21-sprite `HudIcons` 1024×1024 atlas (`Id 9001..9021`) into every HUD controller and `DiabloHudBar`, while fixing the three visual defects observed in Studio playtesting (Settings gear floating at mid-left, rectangular HP/Energy orb clipping, and bottom-clipped PVP button).

## 2. Scope & Files
### Prerequisite (Already Completed by Gemini)
- `src/ReplicatedStorage/Shared/Table/ItemDataSheet.xlsx` & `.txt` contain `Id 9001..9021` (`Category = "HudIcon"`).
- `assets/atlases/HudIcons/source/9001.png..9021.png` and `assets/atlases/HudIcons/pages/HudIconsAtlas_1.png` (`128×128`, `8×8`, `padding = 4`) are built.
- `src/ReplicatedStorage/Core/Atlases/HudIconsSlots.luau` and `HudIconsPages.luau` are generated.

### Create / Modify
- `src/ReplicatedStorage/Core/HudIconUtil.luau` *(NEW — thin `AtlasUtil.createRegistry(HudIconsSlots, HudIconsPages)` wrapper + exported `HudIconIds` constants)*
- `src/ReplicatedStorage/Shared/Rules/DiabloHudRules.luau` (add pure helper `computeOrbGradientStops(ratio: number)` for circular `UIGradient.Transparency` liquid clipping + `getWeaponOrbIconId(weaponType: string?): number`)
- `tests/unit/DiabloHudRules.spec.luau` & `tests/unit/AtlasLayoutRules.spec.luau` (add tests for `HudIconsSlots`, `computeOrbGradientStops`, and `getWeaponOrbIconId`)
- `src/StarterPlayer/StarterPlayerScripts/Client/SettingsController.client.luau` (fix `TopbarSafeInsets` bug + wire `HudIconUtil` `9001`)
- `src/StarterPlayer/StarterPlayerScripts/Client/EquipmentHudController.client.luau` (add leading `HudIconUtil` icons `9002`, `9003`, `9004` to `Equipment`, `Craft`, `Skills` left-rail buttons)
- `src/StarterPlayer/StarterPlayerScripts/Client/PenRosterController.client.luau` (wire `HudIconUtil` `9005` paw print into mid-right `Beasts` icon button with vector fallback)
- `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau` (wire `HudIconUtil` `9006`, `9007`, `9008` into `BottomLeftStats` Friend Bonus, Weapon Mastery, and Gold rows with fallback)
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/Components/DiabloHudBar.luau` (fix circular orb clipping via `UIGradient.Transparency` + wire `9009..9013`, `9016..9021` + fix `PVP` bottom edge clipping + crisp cooldown readability)
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau` (wire `HudIconUtil` `9014`, `9015`, `9009`, `9010`, `9011`, `9012` into Mobile `TouchCombatPad` 6-button radial arc with fallback)

### Out of Scope (Do NOT touch)
- Do NOT edit `ItemDataSheet.xlsx`, `assets/atlases/*`, `HudIconsSlots.luau`, or `HudIconsPages.luau` (user pastes the uploaded Roblox AssetId into `HudIconsPages.luau` manually after uploading `HudIconsAtlas_1.png` in Studio).
- Do NOT edit any `ServerScriptService/` modules or DataStore schemas.
- Do NOT change any gameplay combat/economy formulas.

## 3. Reference
- Atlas registry pattern: `src/ReplicatedStorage/Core/ItemIconUtil.luau`, `src/ReplicatedStorage/Core/MonsterIconUtil.luau`, `src/ReplicatedStorage/Core/AtlasUtil.luau`.
- Approved concept mockups: `hud_concept_pc_1080p` & `hud_concept_mobile_option_b` (clean icons on all buttons, circular glowing orbs with glass bezel, gear icon directly beside Roblox TopBar).

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Core/HudIconUtil.luau`
Mirror `ItemIconUtil.luau` and also expose frozen `Ids` constants so controllers never hardcode raw integers:
```luau
--!strict
local AtlasUtil = require(script.Parent.AtlasUtil)
local Slots = require(script.Parent.Atlases.HudIconsSlots)
local Pages = require(script.Parent.Atlases.HudIconsPages)

local registry = AtlasUtil.createRegistry(Slots, Pages)

local HudIconUtil = {
	Ids = table.freeze({
		Settings = 9001,
		Equipment = 9002,
		Craft = 9003,
		Skills = 9004,
		Beasts = 9005,
		FriendBonus = 9006,
		Mastery = 9007,
		Gold = 9008,
		SkillSpecial = 9009,
		Skill1 = 9010,
		Skill2 = 9011,
		SkillDodge = 9012,
		Pvp = 9013,
		Attack = 9014,
		Jump = 9015,
		OrbHealth = 9016,
		OrbGreatsword = 9017,
		OrbHammer = 9018,
		OrbDualBlades = 9019,
		OrbStaff = 9020,
		OrbGlassOverlay = 9021,
	}),
	getCell = registry.getCell,
	hasAtlas = registry.hasAtlas,
	applyIcon = registry.applyIcon,
	applyToImage = registry.applyToImage,
}

return HudIconUtil
```
*(Check exact method names exported by `AtlasUtil.createRegistry` in `src/ReplicatedStorage/Core/AtlasUtil.luau` and forward all of them cleanly!)*

### 4.2 Pure Helpers in `DiabloHudRules.luau`
Add two pure functions (zero Roblox globals):
1. `DiabloHudRules.getWeaponOrbIconId(weaponType: string?): number`:
   - `"Greatsword"` -> `9017`, `"Hammer"` -> `9018`, `"DualBlades"` -> `9019`, `"Staff"` -> `9020`, nil/unknown -> `9017`.
2. `DiabloHudRules.computeOrbMaskTransition(fillRatio: number): { fullyEmpty: boolean, fullyFull: boolean, solidEnd: number, clearStart: number }`:
   - Clamps `ratio = math.clamp(fillRatio, 0, 1)` (non-finite -> `0`).
   - `ratio <= 0.001`: `fullyEmpty = true, fullyFull = false, solidEnd = 0, clearStart = 0`.
   - `ratio >= 0.999`: `fullyEmpty = false, fullyFull = true, solidEnd = 1, clearStart = 1`.
   - Otherwise: `solidEnd = math.clamp(ratio - 0.01, 0.001, 0.985)`, `clearStart = math.clamp(ratio + 0.01, solidEnd + 0.002, 0.999)` so Roblox `NumberSequence` keypoints `(0, 0), (solidEnd, 0), (clearStart, 1), (1, 1)` are ALWAYS strictly ascending (`0 < solidEnd < clearStart < 1`) and never throw an invalid `NumberSequence` error!

### 4.3 Critical Live Bug Fixes (Observed in Playtest Screenshot)

#### Fix A: `SettingsController.client.luau` — Settings Gear Stuck at Mid-Left (`Y = 0.5`)
- **Root Cause**: Line 66 (`topbarGui.IgnoreGuiInset = false`) overwrites `topbarGui.ScreenInsets = Enum.ScreenInsets.TopbarSafeInsets` back to `CoreUISafeInsets` (full viewport height!), so `Position = UDim2.new(0, 10, 0.5, 0)` placed the gear at the vertical middle of the screen near `Skills`!
- **Required Fix**:
  1. Set `topbarGui.ScreenInsets = Enum.ScreenInsets.TopbarSafeInsets` and **REMOVE `topbarGui.IgnoreGuiInset = false`** (never write `IgnoreGuiInset` after setting `ScreenInsets`!).
  2. Add a resilient layout updater connected to `topbarGui:GetPropertyChangedSignal("AbsoluteSize")` and `GuiService:GetPropertyChangedSignal("TopbarInset")`:
     - When `topbarGui.AbsoluteSize.Y > 0 and topbarGui.AbsoluteSize.Y <= 96` (normal `TopbarSafeInsets` strip): position `gearButton` at `AnchorPoint(0, 0.5)`, `UDim2.new(0, 8, 0.5, 0)` (`44×44` matching native Roblox Unibar icons).
     - Fallback if Studio reports `AbsoluteSize.Y > 96`: read `local inset = GuiService.TopbarInset` and position `gearButton` at `AnchorPoint(0, 0)`, `UDim2.fromOffset(math.max(inset.Min.X, 168) + 8, math.max(inset.Min.Y, 4) + math.max(0, math.floor((math.max(inset.Height, 44) - 44) / 2)))`.
  3. Mount an `ImageLabel` (`30×30`, centered) applying `HudIconUtil.Ids.Settings` (`9001`). Hide the fallback primitive `GearEmblem` whenever `HudIconUtil.applyIcon(...)` returns `true` (atlas AssetId set), and keep `GearEmblem` visible as fallback when AssetId is `0`.

#### Fix B: `DiabloHudBar.luau` — Square Red HP Orb Clipping + True Circular Liquid Orbs + PVP Edge Clipping
- **Root Cause 1**: Roblox `ClipsDescendants = true` ALWAYS clips to a rectangle, ignoring `UICorner(1, 0)` — causing the red HP fill frame to stick out as a red square outside the circular border!
- **Required Fix 1 (True Circular Bottom-to-Top Fill)**:
  1. Remove `ClipsDescendants`-based rectangular fill height resizing completely.
  2. Inside each orb (`HP` & `Energy`), stack 3 circular centered layers (`AnchorPoint(0.5, 0.5)`, `Position(0.5, 0.5)`):
     - **Layer 1 (Empty Dark Cavity)**: circular dark slate `Frame` (`#0F172A`, `UICorner(1, 0)`).
     - **Layer 2 (Liquid Fill — TRUE CIRCLE)**:
       - **Atlas Mode (`HudIconUtil` AssetId configured)**: `ImageLabel` (`Size = UDim2.new(1, -12, 1, -12)`) showing `9016` (HP) or `DiabloHudRules.getWeaponOrbIconId(weaponType)` (`9017..9020`).
       - **Fallback Mode (AssetId == 0)**: circular `Frame` (`UICorner(1, 0)`, `Size = UDim2.new(1, -12, 1, -12)`) tinted with `UIThemeTokens.getOrbPalette(...)` color.
       - Apply a child `UIGradient` (`Name = "LiquidMask"`, **`Rotation = -90`** so `0.0` is bottom and `1.0` is top!) whose `.Transparency` is driven by `DiabloHudRules.computeOrbMaskTransition(ratio)`:
         - `fullyEmpty` -> `liquid.Visible = false`
         - `fullyFull` -> `liquid.Visible = true`, `NumberSequence.new(0)`
         - partial -> `liquid.Visible = true`, `NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(m.solidEnd, 0), NumberSequenceKeypoint.new(m.clearStart, 1), NumberSequenceKeypoint.new(1, 1) })`
       - Result: **100% mathematically circular fill from 0% to 100%** in BOTH atlas mode AND fallback mode — zero square corners ever!
     - **Layer 3 (Glass Specular & Metallic Bezel Overlay)**:
       - `ImageLabel` (`Size = UDim2.fromScale(1, 1)`, `ZIndex` above Liquid) applying `HudIconUtil.Ids.OrbGlassOverlay` (`9021`). When atlas is loaded, hide the redundant inner fallback strokes/gloss ovals so the painted glass bezel shines cleanly!
- **Root Cause 2 (`PVP` Button Clipped at Screen Bottom)**:
  - The circular `PVP` button was anchored too low on the right Energy Orb, extending past the bottom edge of `root` (`y > 1080`).
- **Required Fix 2**:
  - Position `pvpButton` with `AnchorPoint = Vector2.new(0.5, 0.5)` tucked cleanly inside the bottom-left arc of the Energy Orb (`Position = UDim2.new(0, 10, 1, -24)` relative to the Energy Orb frame) so its bottom edge stays strictly inside `DiabloHudBar.root` bounds with zero screen-edge clipping!
  - Apply `HudIconUtil.Ids.Pvp` (`9013`) centered inside `pvpButton` (tinted via `ImageColor3 = color(palette.iconTint)`), hiding primitive sword frames when atlas is loaded.
- **Skill Slot Atlas Icons (`Q/E/R/Shift`) & Cooldown Clarity**:
  - Mount centered `ImageLabel` (`56×56`) on each of the 4 skill buttons (`9009` Special, `9010` Skill1, `9011` Skill2, `9012` Dodge), hiding primitive `iconParts` when atlas is loaded.
  - Ensure `curtain` (`ZIndex = 7`, dark `#090D16` at `BackgroundTransparency = 0.28`) renders ABOVE the skill icon (`ZIndex = 5`), and `timer` label (`ZIndex = 8`, bold white `GothamBlack` with `2px` dark stroke) renders cleanly centered ABOVE `curtain` so cooldowns (`2.4s`) are 100% legible and never muddy!

#### Fix C: Wire Remaining `HudIcons` Sprites Across Controllers (With Safe Fallback)
1. `EquipmentHudController.client.luau`: Add a `36×36` left-aligned `ImageLabel` inside each of the 3 Left-Middle rail buttons (`Equipment` -> `9002`, `Craft` -> `9003`, `Skills` -> `9004`), shifting button label `PaddingLeft` when the atlas icon is active so icon + text never overlap.
2. `PenRosterController.client.luau`: Mount a `64×64` centered `ImageLabel` inside the mid-right orange-gold `Beasts` button applying `9005`, hiding primitive paw ovals when atlas is active.
3. `IdleHudController.client.luau`: Mount `42×42` `ImageLabel`s inside `BottomLeftStats` rows (`FriendBonusRow` -> `9006`, `WeaponMasteryRow` -> `9007`, `GoldRow` -> `9008`), hiding primitive vector badges when atlas is active.
4. `CombatController.client.luau`: Mount centered `ImageLabel`s inside the 6 Mobile `TouchCombatPad` radial buttons (`Attack` -> `9014`, `Jump` -> `9015`, `Special` -> `9009`, `Skill1` -> `9010`, `Skill2` -> `9011`, `Dodge` -> `9012`), keeping text labels hidden or subtle when the atlas icon is active so the touch buttons match our approved Mobile Option B mockup!

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/AtlasLayoutRules.spec.luau` verifies `HudIconsSlots` maps all 21 IDs (`9001..9021`) to slots `0..20` (`CellSize = 128`, `Grid = 8`, `Padding = 4`).
- [x] `tests/unit/DiabloHudRules.spec.luau` verifies `getWeaponOrbIconId` for all 4 weapons + nil/unknown fallback, and verifies `computeOrbMaskTransition` guarantees `0 < solidEnd < clearStart < 1` across `0`, `0.0001`, `0.01`, `0.5`, `0.99`, `0.9999`, `1`, `-1`, `2`, `NaN`.
- [x] Zero `IgnoreGuiInset = false` after `ScreenInsets = TopbarSafeInsets` in `SettingsController.client.luau`.
- [x] Zero `ClipsDescendants`-based rectangular fill height resizing in `DiabloHudBar.luau`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content-check + `lune`).

## 7. Completion Note
`HudIconUtil` forwards `AtlasUtil.createRegistry` (`get`, `apply`, `clear`, `getAtlasAssetIds`, `setAtlasImageId`) and aliases `applyIcon`. Orbs use `computeOrbMaskTransition` with `UIGradient.Rotation = -90` instead of a clipped rectangle. Settings gear listens to `AbsoluteSize` and `TopbarInset` and no longer writes `IgnoreGuiInset`. PVP sits at `UDim2.new(0, 10, 1, -24)` on the energy orb. `verify.ps1`: `PASS 618/618 (75 files)`. `HudIconsPages.luau` AssetId `90645042717484` was left in place; only a StyLua indent space was removed so the gate could pass.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-099.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT edit .xlsx files, assets/atlases/*, HudIconsSlots.luau, or HudIconsPages.luau.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
