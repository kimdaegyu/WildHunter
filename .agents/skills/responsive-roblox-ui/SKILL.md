---
name: responsive-roblox-ui
description: >-
  Build or refactor any WildHunter Roblox HUD, modal, touch control, or 3D
  BillboardGui so proportions stay identical across Mobile Phones, Tablets/iPads,
  High-Res PC (1080p/1440p/4K), and resizable PC Windowed mode.
---

# Responsive Roblox UI (WildHunter Cross-Platform Standard)

Read `docs/UI_GUIDELINES.md` before creating or editing any `ScreenGui` or `BillboardGui`.

## Mandatory Rules
1. **Virtual `1920 × 1080` Canvas**:
   - NEVER mount fixed-pixel frames directly under a `ScreenGui`.
   - Always create screens via `ReplicatedStorage.Core.ResponsiveCanvas.create(playerGui, name, options)`.
   - `ResponsiveCanvas` enforces `ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets`, computes uniform `scale = min(safeW / 1920, safeH / 1080)` via pure `Shared.Rules.ResponsiveUiRules`, resizes `CanvasRoot` to `(safeW / scale, safeH / scale)`, and listens to `AbsoluteSize` / `ViewportSize` changes live (windowed mode & device rotation safe).
2. **Edge-Anchored Zones & Mobile Touch Clearance**:
   - Anchor persistent HUD widgets to edges (`Top-Center`, `Left-Middle`, `Bottom-Left`, `Right-Middle`, `Bottom-Center`) inside `handle.root`.
   - NEVER place Lobby/Menu buttons in the **Bottom-Right Mobile Jump/Combat Zone** (`Y >= 0.66`, `X >= 0.72`).
   - Center modals (`AnchorPoint(0.5, 0.5)`, `Position(0.5, 0, 0.5, 0)`) MUST stay within `1280 × 860` design pixels so they fit inside the guaranteed `>= 1920 × 1080` virtual bounds on every aspect ratio.
3. **Bold Mobile-First Design Typography + Localization Fit**:
   - Design fonts for `1920 × 1080`: Headlines `36–48`, Buttons/HUD `24–30`, Secondary `20–24` (never `< 20` design px).
   - Call `ResponsiveCanvas.fitText(label, maxDesignSize, minDesignSize)` (`TextScaled = true` + `UITextSizeConstraint`) and set `AutoLocalize = false` on all localized labels.
4. **3D `BillboardGui` Stud Scaling Only**:
   - NEVER use `UDim2.fromOffset(...)` for `BillboardGui.Size`.
   - Always use stud-based `UDim2.fromScale(studsW, studsH)` (e.g. `UDim2.fromScale(7.5, 1.8)`).
5. **Automated Layout Verification**:
   - Whenever adding new HUD zones or modals, add/update pure rect assertions in `tests/unit/ResponsiveUiRules.spec.luau` verifying zero overlap across Phone (`667×375`, `844×390`), Tablet (`1024×768`), Windowed (`960×540`, `800×600`), and Desktop (`1920×1080`, `2560×1440`, `3840×2160`).
   - Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1`.
