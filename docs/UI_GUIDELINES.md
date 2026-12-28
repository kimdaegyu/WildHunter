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

## 2. Canonical HUD Layout Zones (Edge-Anchored Inside `CanvasRoot` + `TopbarSafeInsets`)

Always anchor persistent HUD zones to screen edges/corners using **Scale-based positions + design-pixel margins** inside `CanvasRoot`, and place Roblox-TopBar-aligned circular controls inside a dedicated `ScreenInsets = Enum.ScreenInsets.TopbarSafeInsets` container so they sit cleanly beside Roblox's native TopBar icons (`[Roblox] [=] [Chat]`) without overlap on any device:

| Zone | `AnchorPoint` | `Position` (in `CanvasRoot` / TopBar) | Purpose | Touch/Mobile & Windowed Rule |
|---|---|---|---|---|
| **Top-Left (TopBar Strip)** | `(0, 0.5)` | `TopbarSafeInsets` (`UDim2.new(0, 10, 0.5, 0)`) | Circular dark **Settings gear icon button** (`44×44` native TopBar scale; icon-only, no text). **No Dungeon button in Lobby** (enter Dungeons exclusively via the 1F Lobby center portal). Inside Dungeon (`activeFloor ~= nil`), `Return to Lobby` + `OpenParty` render cleanly below the TopBar safe margin (`y >= 72`). | Automatically tracks Roblox Unibar width/height across Mobile notch, Tablet, 1080p/4K PC, and Windowed mode |
| **Top-Center** | `(0.5, 0)` | `UDim2.new(0.5, 0, 0, 14)` | **Default EMPTY in Lobby** (open sky; old Pen/Dummy/Mastery top bar removed). Used strictly for transient banners (Offline Reward toast, Dummy Auto-Train banner, Carry Cage bar) and **Dungeon Boss 4-Axis HUD** while in Boss Arena. | Transient banners & Boss HUD stay `<= 134` design px below top margin |
| **Top-Right** | — | *(Empty)* | Reserved open space (Settings button moved to Top-Left TopBar strip). | Keeps top-right clear for Roblox leaderboard/chat/camera view |
| **Left-Middle Rail** | `(0, 0.5)` | `UDim2.new(0, 24, 0.44, 0)` | Primary menu buttons (`Equipment`, `Skills`; legacy `Craft` button temporarily hidden until Equipment Enhancement revamp) + **1 compact Step-Up EXP Boost BM button** (`[⚡ 2x EXP \| 3 R$]` → `4x \| 19 R$` → `8x \| 79 R$` → `16x \| 249 R$` → `32x \| 599 R$`, showing ONLY the next unowned tier) + **1 compact Monthly Boost badge** (`30D 2x EXP & 2x Drop \| 299 R$` / `D-XX` remaining). | Keep bottom edge strictly above `Y = 0.66` to clear mobile movement thumbstick; never render all 5 Step-Up tiers simultaneously |
| **Right-Middle Rail** | `(1, 0.5)` | `UDim2.new(1, -24, 0.40, 0)` | Single unified square **icon-only `Beasts` button** (`88×88` design px, warm orange-gold with beast paw emblem, zero text label; opens the unified Full-SafeArea `Beasts / Cages` modal). Displays a compact top-right count badge when `#cageInventory > 0` (cyan normal, crimson when bag full) or an emerald dot when a Pen cage is ready to open. Separate `CageBag` HUD button removed (`TASK-114`). | **MUST end above `Y = 0.66`** so it NEVER overlaps the Bottom-Right Mobile Touch Combat Pad |
| **Bottom-Left** | `(0, 1)` | `UDim2.new(0, 24, 1, -20)` *(PC)* / clear of thumbstick *(Mobile)* | Borderless floating **Icon + Number** 3-row stat stack (no heavy panel background, `Active = false` for touch passthrough): ① **Friend Bonus** (`+10%..+30%`, visible ONLY when Roblox friends are in the same server), ② **Hunter EXP** (BigNum formatted `EXP` current/rate, e.g. `12.4M` / `+38.1K/s`, replacing legacy Weapon Mastery), ③ **Gold** (coin icon + `4.7M` — no `"Gold"` text, no `+Gold/s` subtext). | Compact (`<= 280 × 174` design px), `Active = false`; on Mobile (`Touch`) shifts right of the left thumbstick or keeps clean non-blocking passthrough without overlapping the HP Orb |
| **Bottom-Center (Diablo-Style Action HUD)** | `(0.5, 1)` | `UDim2.new(0.5, 0, 1, -14)` | **Dual-Orb Action HUD** (weapon 1–4 swap buttons, weapon name caption, and charging gauge removed — weapon changes solely via `Equipment` modal): **Left Red HP Orb** (liquid bottom-to-top fill, no inner text) → **Hunter Level diamond badge** (at left end of EXP bar) + **10-segment golden Hunter EXP bar** → **4 Skill Slots** (`Q` Special radiant when full, `E` Skill1 with cooldown sweep + `X.Xs`, `R` Skill2 with cooldown sweep, `Shift` Dodge with cooldown sweep) → **Right 4-Weapon-Colored Special Energy Orb** (no inner text) + **Lobby-only circular `PVP` ON/OFF toggle button** tucked at the bottom-left edge of the Energy Orb. | **Mobile Option B (Zero-Duplication Action Layout)**: On `InputMode == "Touch"`, hide the 4 duplicate skill slots inside the Bottom-Center HUD so the bar collapses into a compact **HP Orb + Lv/EXP Bridge + Energy Orb (+Lobby PVP)** (`<= 520 × 138` design px), giving maximum horizontal clearance between the left thumbstick and right-thumb 6-button `TouchCombatPad`. On `Keyboard`, full width `<= 780 × 146` design px. |
| **Bottom-Right (Reserved)** | `(1, 1)` | `UDim2.new(1, -20, 1, -18)` | **Mobile Ergonomic Two-Hand Touch Zone** (`440 × 356` reserved jump/combat zone; `400 × 330` `TouchCombatPad`, `Y >= 0.66`, `X >= 0.72`) | NEVER place non-combat lobby buttons here! Houses the 6-button right-thumb radial arc (`Attack` anchor + `Jump`, `Dodge`, `Skill1`, `Skill2`, `Special` with `>= 12px` gutters, synced cooldown sweeps & `Special` full-gauge glow) while suppressing Roblox's duplicate default `TouchJumpButton` when `InputMode.get() == "Touch"` |
| **Center Modal (Standard)** | `(0.5, 0.5)` | `UDim2.fromScale(0.5, 0.5)` | Shops, Floor Selector, Boss Settlement, Settings modals | Max safe box `1280 × 860` design px (fits inside guaranteed `1920 × 1080` minimum virtual bounds on every device!) |
| **Full-SafeArea Modals (`Equipment / Craft / Skills` & `Beasts / Cages`)** | `(0.5, 0)` | `UDim2.new(0.5, 0, 0, layout.modalTop)` | High-density **Equipment / Craft / Skills** (`TASK-103..111`) and unified **Beasts / Cages** (`TASK-114`, `docs/PEN_GUI_AND_CAGE_SYSTEM_SPEC.md`) management screens. Opens with **all persistent gameplay HUD hidden** via `FullSafeModalOwner` + `FullSafeModalOpen` (Left Rail, Right Beasts, Bottom-Left Currency, Bottom-Center Diablo HUD, Mobile `TouchCombatPad`) while strictly clearing **BOTH** Roblox TopBar (`GuiService:GetGuiInset().Y`, minimum `84` design px below top) and `DeviceSafeInsets` (iPhone Dynamic Island & Home Indicator). | Uses `~96%` of safe bounds strictly **below** TopBar (`AnchorPoint(0.5, 0)`, `Position(0.5, 0, 0, modalTop)`). **9-Slice Visual System**: Uses dedicated 9-Slice PNG skins (`assets/ui/skins/*_9Slice.png`) for Modal/Card/Inset panels, 3D Pop buttons, 5-Grade rarity frames (`GradeDataSheet.ColorHex`), empty slot frames, and white/gold selection ring overlays. **Beasts / Cages Modal (`TASK-114`)**: Dark slate header with `Beasts` + `Cages` tabs + live Pen Income / Slot pills; `Beasts` tab uses `Deployed` + `Tamed Storage` + right persistent `Beast Inspector` (`Lock`, `Deploy`/`Recall`/`Swap`, `Dismantle`, `Batch Dismantle`, `Auto Best`); `Cages` tab uses `Incubating in Pen (8 slots)` + grade-tiered `Cage Bag` (`HudIcons 9051..9055`) + right persistent `Cage Inspector` (`Guaranteed Grade`, `Tame Time`, `Possible Beasts`, `Place in Pen`). All `ScrollingFrame`s set **`ScrollBarThickness = 0`**. |

> **Anti-Overlap Invariant**: Every HUD zone rectangle inside `1920 × 1080` (both PC `Keyboard` full Diablo bar and Mobile `Touch` compact Diablo bar + 6-button `TouchCombatPad`) MUST be verified non-overlapping in Lune unit tests (`ResponsiveUiRules.rectsOverlap`) across Mobile (`667×375`, `844×390`, `915×412`), Tablet (`1024×768`), Windowed PC (`960×540`, `800×600`, `700×700`), and Desktop (`1920×1080`, `2560×1440`, `3840×2160`).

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
  - **Mobile `MinTextSize` Pitfall**: Roblox evaluates `UITextSizeConstraint.MinTextSize` in **final screen pixels** (after `UIScale`), NOT virtual design pixels. Never pass `minDesignSize >= 18` on buttons/badges that must shrink on `~0.36×` phones — use `8–10` so `TextScaled` never overflows horizontally on mobile (`"Equipment"` -> `"Equi"`).
- **Default Roblox CoreGui Health Bar**: Disabled via `StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)` because the Diablo-style Bottom-Center Red HP Orb is the canonical player health display in both Lobby and Dungeons.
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

- Use `InputMode.get()` / `InputMode.onChanged` (ported from `KDefenceSimulator`) to switch input hints, Bottom-Center Diablo HUD mode, and combat touch buttons cleanly:
  - `"Keyboard"`: Show full Bottom-Center Diablo HUD (HP Orb + Lv/EXP + `Q / E / R / Shift` skill slots with PC keycaps + Weapon Energy Orb + Lobby PVP round toggle); hide Bottom-Right `TouchCombatPad`.
  - `"Touch"` (**Option B Zero-Duplication Action Layout**): Collapse Bottom-Center Diablo HUD to compact status mode (HP Orb + Lv/EXP bridge + Weapon Energy Orb + Lobby PVP round toggle — hiding the 4 duplicate center skill slots); show ergonomic two-hand `TouchCombatPad` in Bottom-Right safe zone (left thumbstick + right-thumb 6-button radial arc with `Attack`, `Jump`, `Dodge`, `Skill1`, `Skill2`, `Special` and cooldown/full-gauge feedback; hides Roblox default `TouchJumpButton`); hide PC keycap badges.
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

### 6.3 Diablo-Style Dual-Orb & Weapon Energy Tokens (`UIThemeTokens.ORBS`)

All bottom-center orb fills, highlights, glows, and Lobby PVP toggle states MUST come from `UIThemeTokens`:

| Role / WeaponType | Top Highlight Hex | Mid Liquid Hex | Deep Base Hex | Active Glow / Rim Hex |
|---|---|---|---|---|
| **HP Orb (`Health`)** | `#FCA5A5` | `#EF4444` | `#991B1B` | `#DC2626` |
| **Greatsword (`Greatsword`)** | `#FDBA74` | `#F97316` | `#B91C1C` | `#EF4444` |
| **Hammer (`Hammer`)** | `#FEF08A` | `#F59E0B` | `#B45309` | `#FDE047` |
| **DualBlades (`DualBlades`)** | `#67E8F9` | `#06B6D4` | `#0E7490` | `#38BDF8` |
| **Staff (`Staff`)** | `#D8B4FE` | `#A855F7` | `#6B21A8` | `#C084FC` |
| **Lobby PVP `OFF`** | `#475569` | `#334155` | `#1E293B` | `#64748B` |
| **Lobby PVP `ON`** | `#FCA5A5` | `#EF4444` | `#991B1B` | `#F87171` |

- **Orb Display Rule**: HP and Special Energy orbs display **clean liquid fill only** (bottom-to-top fill ratio `0..1`, inner specular gloss, full-gauge rim pulse) — **no overlaid numeric text inside orbs**.
- **Hunter Level & EXP Bar**: Gold-rimmed dark slate diamond Level badge anchored at the **left end** of a 10-segment golden EXP bar (`#F59E0B` → `#FDE047`).

### 6.4 Shape, Depth & Motion Rules (`1920 × 1080` Design Units)

- **Corners (`UICorner`)**: Modal `22px`, Button/Card/HUD Panel `16px`, Inner Card/Pill `12px`, Badge/Keycap `8px`.
- **Strokes (`UIStroke`)**: Outer dark contour `3px` (`#090D16`), inner rim `2px` (`#334155`), text contour `2px` (`#090D16`).
- **Roblox Pop 3D Button Feel (`PopButton`)**:
  - Top vertical `UIGradient` (light highlight → saturated mid → deep base) + translucent white top gloss highlight (`Transparency = 0.72 → 1.0`).
  - Bottom `5–6px` 3D shadow lip frame beneath the button face; pressing shifts the face down `+3px` cleanly with a fast spring/Quad tween (`0.08s`).
- **9-Slice Skin Upgrade Rule (`TASK-107`)**: Production modals, cards, inset boxes, Pop 3D buttons, and 5-grade gear slots use crisp `128×128` / `128×96` **9-Slice PNG skins** (`assets/ui/skins/*_9Slice.png`, registered in `ReplicatedStorage.Core.UiSkinAssets`) with `ScaleType = Enum.ScaleType.Slice` so bevel rims, specular highlights, and 5-grade inner glows match the visual mockups cleanly at 4K and mobile resolutions alike, falling back gracefully to native Style 1 colors when offline.
