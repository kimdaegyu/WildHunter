# WildHunter — Cross-Platform Responsive UI Guidelines

> **SSOT Rule**: Every Roblox UI in WildHunter (`ScreenGui` HUDs, Modals, Popups, Touch Controls, and 3D `BillboardGui`s) MUST look proportionally identical across **Mobile Phones (20:9 / 19.5:9)**, **Tablets / iPads (4:3 / 3:2)**, **PC High-Resolution (1080p / 1440p / 4K)**, and **PC Windowed / Resizable Windows** without clipping or overlapping.

---

## 1. Core Architecture: Virtual `1920 × 1080` Canvas + Uniform `UIScale`

Never author HUD or Modal elements in raw screen-pixel offsets directly under a `ScreenGui` (fixed `640px` frames cover 75%+ of a phone screen and shrink on 4K displays).

Instead, **ALL 2D UIs MUST mount inside `ReplicatedStorage.Core.ResponsiveCanvas`**:

1. **`ScreenGui` Settings (Mandatory)**:
   - `ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets` (automatically clears iPhone notch/Dynamic Island, Roblox Topbar, and iOS Home Indicator).
   - `IgnoreGuiInset = false`
   - `ResetOnSpawn = false`
   - `ZIndexBehavior = Enum.ZIndexBehavior.Sibling`
2. **Virtual Design Canvas Formula (`Shared.Rules.ResponsiveUiRules.computeCanvas`)**:
   - Reference design resolution: **`1920 × 1080`** (`16:9`).
   - Given the `ScreenGui` safe-area dimensions `(safeW, safeH)`:
     ```luau
     scale = math.clamp(math.min(safeW / 1920, safeH / 1080), 0.2, 3.0)
     virtualW = safeW / scale   -- Mathematically guaranteed >= 1920
     virtualH = safeH / scale   -- Mathematically guaranteed >= 1080
     ```
   - `CanvasRoot` (`Frame`, `BackgroundTransparency = 1`):
     - `AnchorPoint = Vector2.new(0.5, 0.5)`
     - `Position = UDim2.fromScale(0.5, 0.5)`
     - `Size = UDim2.fromOffset(virtualW, virtualH)`
     - Child `UIScale.Scale = scale`
   - **Why this works on EVERY screen**:
     - **1080p / 1440p / 4K PC (16:9)**: `virtual = 1920 × 1080` (`scale = 1.0 / 1.333 / 2.0`) -> **exact same % of screen** at every PC resolution!
     - **Mobile Phone (e.g., 844×390, 21.6:9)**: `scale = 0.361`, `virtual = 2337 × 1080` -> vertical height matches PC 1:1 while left/right edge rails hug the true safe screen edges instead of floating in a letterbox!
     - **Tablet / iPad (1024×768, 4:3) & Narrow PC Window (900×700)**: `scale` clamps to width so `virtualW = 1920`, `virtualH >= 1080` -> left, center, and right HUD elements **never collide or clip horizontally**!
   - Recomputes automatically on `ScreenGui:GetPropertyChangedSignal("AbsoluteSize")` and `Camera:GetPropertyChangedSignal("ViewportSize")` so dragging a Windows PC window live never breaks alignment.

---

## 2. Canonical HUD Layout Zones (Edge-Anchored Inside `CanvasRoot`)

Always anchor persistent HUD zones to screen edges/corners using **Scale-based positions + design-pixel margins** inside `CanvasRoot`:

| Zone | `AnchorPoint` | `Position` (in `CanvasRoot`) | Purpose | Touch/Mobile Rule |
|---|---|---|---|---|
| **Top-Center** | `(0.5, 0)` | `UDim2.new(0.5, 0, 0, 14)` | Compact status strip (Lv, Mastery, Cages, Pen), Boss HP bar, temporary Toast/Offline banner | Keep height `<= 90` design px (`<= 8.3%` of height) so center 3D view stays wide open |
| **Left-Middle Rail** | `(0, 0.5)` | `UDim2.new(0, 24, 0.46, 0)` | Primary menu buttons (Shop, Index, Equipment, Skill Tree) | Keep bottom edge above `Y = 0.68` to clear mobile thumbstick |
| **Bottom-Left** | `(0, 1)` | `UDim2.new(0, 24, 1, -20)` | Primary currency display (`Gold`, `+Gold/s`, `Gems`) — compact & non-interactive | Keep compact (`<= 320 × 96` design px) and `Active = false` so touch drag passes through |
| **Right-Middle Rail** | `(1, 0.5)` | `UDim2.new(1, -24, 0.43, 0)` | Quick actions (Lobby actions, Cage/Beast/Craft shortcuts, PVP toggle) | **MUST end above `Y = 0.66`** so it NEVER overlaps the Mobile Jump / Combat Touch buttons! |
| **Bottom-Right (Reserved)** | `(1, 1)` | `UDim2.new(1, -20, 1, -18)` | **Mobile Ergonomic Two-Hand Touch Zone** (`440 × 356` reserved jump/combat zone; `400 × 330` `TouchCombatPad`, `Y >= 0.66`, `X >= 0.72`) | NEVER place non-combat lobby buttons here! Houses the 6-button right-thumb radial arc (`Attack` anchor + `Jump`, `Dodge`, `Skill1`, `Skill2`, `Special` with `>= 12px` gutters; `Tackle` removed in `TASK-064`) while suppressing Roblox's duplicate default `TouchJumpButton` when `InputMode.get() == "Touch"` |
| **Bottom-Center** | `(0.5, 1)` | `UDim2.new(0.5, 0, 1, -18)` | Weapon/Skill hotbar & Combat Gauge bar | Keep height `<= 120` design px and width `<= 680` design px |
| **Center Modal** | `(0.5, 0.5)` | `UDim2.fromScale(0.5, 0.5)` | Shops, Workbench, Equipment, Boss Settlement modals | Max safe box `1280 × 860` design px (fits inside guaranteed `1920 × 1080` minimum virtual bounds on every device!) |

> **Anti-Overlap Invariant**: Every HUD zone rectangle inside `1920 × 1080` MUST be verified non-overlapping in Lune unit tests (`ResponsiveUiRules.rectsOverlap`) across Mobile (`667×375`, `844×390`), Tablet (`1024×768`), Windowed PC (`960×540`, `800×600`), and Desktop (`1920×1080`, `2560×1440`, `3840×2160`).

---

## 3. Mobile-First Typography & Localization Fit (`1920 × 1080` Design Units)

Because mobile scales down to `~0.35×` of `1920 × 1080`, desktop-web font sizes (`14–16px`) become unreadable (`5px`) on phones. Author all text in **bold game-UI design pixels**:

| Role | Design `MaxTextSize` (at `1920×1080`) | Resulting Size on iPhone (`~0.36×`) |
|---|---|---|
| Primary Currency / Headline | `36 – 48` | `13 – 17 px` |
| Modal Title / Toast Banner | `30 – 36` | `11 – 13 px` |
| Button Label / Primary HUD Stat | `24 – 30` | `9 – 11 px` |
| Secondary Label / Badge | `20 – 24` | `7.5 – 9 px` (minimum `20` design px!) |

- **Mandatory Localization Overflow Guard**: Use `ResponsiveCanvas.fitText(label, maxDesignSize, minDesignSize?)` (`TextScaled = true` + `UITextSizeConstraint`) on every localized `TextLabel` / `TextButton` so English, Korean, and future languages (`ja`, `es`, `pt`, `de`) shrink gracefully instead of clipping or overflowing containers.
- Always set `AutoLocalize = false` on labels driven by `ReplicatedStorage.Core.Localization`.

---

## 4. 3D World `BillboardGui` Rule (Stud-Scaled Only!)

**NEVER** use pixel offsets (`UDim2.fromOffset(220, 48)`) on 3D world `BillboardGui`s (`TrainingDummy`, `DungeonPortal`, `OwnerSign`, Capture Cages, Companions, Mob/Boss overhead bars):
- A `220px`-wide pixel billboard looks fine on a `1920px` PC screen (`11%` width), but covers **`30%+` of an iPhone screen** and visually explodes across the horizon!
- **Mandatory Standard**: Size every 3D `BillboardGui` in **studs (`UDim2.fromScale(studsW, studsH)`)** so it scales naturally with 3D perspective and viewport height across Mobile, Tablet, and 4K PC:
  - Major Landmark (`DungeonPortal`): `UDim2.fromScale(12, 2.6)`, `MaxDistance = 140`
  - NPC / Dummy / Plot Sign: `UDim2.fromScale(7.5, 1.8)`, `MaxDistance = 90`
  - Small Props (Capture Cages / Companions): `UDim2.fromScale(5.5, 1.5)`, `MaxDistance = 65`
- Inside the `BillboardGui`, set `TextLabel.Size = UDim2.fromScale(1, 1)` and `TextScaled = true` (with optional `UITextSizeConstraint` `MaxTextSize = 36`).

---

## 5. Input Mode Adaptation (`ReplicatedStorage.Core.InputMode`)

- Use `InputMode.get()` / `InputMode.onChanged` (ported from `KDefenceSimulator`) to switch input hints and combat touch buttons cleanly:
  - `"Keyboard"`: Show PC keybind badges (`LMB`, `Shift`, `Space`, `Q`, `E`, `R`), hide combat touch buttons.
  - `"Touch"`: Show ergonomic two-hand combat touch pad in Bottom-Right safe zone (left thumbstick + right-thumb radial arc with dedicated `Jump` button; hides Roblox default `TouchJumpButton`); hide PC keybind hints.
  - `"Gamepad"`: Show Gamepad prompts when connected.
- Never judge PC vs Mobile solely from `UserInputService.TouchEnabled` (touchscreen laptops report `TouchEnabled = true`!).

---

## 6. Official Visual Design System (Confirmed: Style 1 — Deep Slate Action Pop)

All production UI screens MUST inherit colors, corners, strokes, and gradients from `ReplicatedStorage.Shared.Config.UIThemeTokens` (pure SSOT) and `StarterPlayerScripts.Client.UI.UITheme` (Roblox `Color3`/`UIGradient` adapter). Never hardcode ad-hoc `Color3.fromRGB(...)` values in feature controllers.

### 6.1 Core Color Tokens (60 : 30 : 10 Ratio)

| Role | Token Key | Hex | RGB | Usage |
|---|---|---|---|---|
| **Panel Base (60%)** | `SurfacePanel` | `#141B2D` | `(20, 27, 45)` | Modal/HUD outer frame base (bottom of gradient) |
| **Panel Top** | `SurfacePanelTop` | `#1D2842` | `(29, 40, 66)` | Modal/HUD gradient top |
| **Inner Card** | `SurfaceCard` | `#1E293B` | `(30, 41, 59)` | Stat rows, inventory slots, sub-panels |
| **Deep Inset** | `SurfaceInset` | `#0F172A` | `(15, 23, 42)` | Bar shells, stat pills, recessed inputs |
| **Outline Stroke** | `StrokeDark` | `#090D16` | `(9, 13, 22)` | Mandatory crisp dark outer stroke (`2–3.5px`) on panels, buttons, text |
| **Inner Rim** | `StrokeRim` | `#334155` | `(51, 65, 85)` | Subtle inner slate rim on dark containers |
| **Primary CTA (20%)** | `AccentEmerald` | `#22C55E` | `(34, 197, 94)` | Tame Cage, Upgrade, Equip, Enter Dungeon (`#4ADE80` top / `#15803D` bottom / `#14532D` 3D lip) |
| **Reward / Gold (10%)** | `AccentGold` | `#FFB800` | `(255, 184, 0)` | Modal ribbons, Gold (`10^200`), Mastery, Claim (`#FDE047` top / `#D97706` bottom / `#78350F` lip) |
| **Combat / Action (5%)** | `AccentCyan` | `#06B6D4` | `(6, 182, 212)` | Combat Gauge (`Q`), Craft/Skill CTA, Dodge i-frame (`#67E8F9` top / `#0E7490` bottom / `#164E63` lip) |
| **Danger / Boss (5%)** | `AccentCrimson` | `#EF4444` | `(239, 68, 68)` | Boss HP bar, PVP ON, Close `X`, Sell/Danger (`#FCA5A5` top / `#B91C1C` bottom / `#7F1D1D` lip) |
| **Boss Sub-Bars** | `AccentAmber` / `AccentOrange` | `#F59E0B` / `#FB923C` | `(245, 158, 11)` / `(251, 146, 60)` | Boss `Stun` gauge & `PartBreak` gauge |
| **Primary Text** | `TextPrimary` | `#F8FAFC` | `(248, 250, 252)` | Headlines, numbers, button labels (paired with `StrokeDark`) |
| **Muted Text** | `TextMuted` | `#94A3B8` | `(148, 163, 184)` | Sub-labels, rates, old stat values |

### 6.2 Unified 5-Grade Rarity Frames (`GradeDataSheet.xlsx` SSOT)

Card borders, grade pills, and glow strokes MUST stay 100% synced with `src/ReplicatedStorage/Shared/Table/GradeDataSheet.txt`:

| GradeId | Code | Border Hex | Label Tint Hex |
|---|---|---|---|
| `1` | `Common` | `#B8C0CC` | `#CBD5E1` |
| `2` | `Rare` | `#3B82F6` | `#60A5FA` |
| `3` | `Epic` | `#A855F7` | `#C084FC` |
| `4` | `Legendary` | `#F59E0B` | `#FCD34D` |
| `5` | `Mythic` | `#EF4444` | `#FCA5A5` |

### 6.3 Shape, Depth & Motion Rules (`1920 × 1080` Design Units)

- **Corners (`UICorner`)**: Modal `22px`, Button/Card/HUD Panel `16px`, Inner Card/Pill `12px`, Badge/Keycap `8px`.
- **Strokes (`UIStroke`)**: Outer dark contour `3px` (`#090D16`), inner rim `2px` (`#334155`), text contour `2px` (`#090D16`).
- **Roblox Pop 3D Button Feel (`PopButton`)**:
  - Top vertical `UIGradient` (light highlight → saturated mid → deep base) + translucent white top gloss highlight (`Transparency = 0.72 → 1.0`).
  - Bottom `5–6px` 3D shadow lip frame beneath the button face; pressing shifts the face down `+3px` cleanly with a fast spring/Quad tween (`0.08s`).
- **Native-First Rule**: Style 1 is designed to be **100% Roblox-native** (`Frame`, `UICorner`, `UIStroke`, `UIGradient`) without needing external 9-slice border PNGs so every widget scales razor-sharp at 4K and mobile resolutions alike.
