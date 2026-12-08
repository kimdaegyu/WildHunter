# TASK-007: Production UI Design System (Style 1) & Idle HUD Upgrade

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Status**: DONE
- **Pillar**: Infra / Idle (Production UI Foundation — Style 1 Deep Slate Action Pop)

## 1. Goal (1-2 sentences)
Implement WildHunter's confirmed **Style 1 (Deep Slate Navy + Pop Emerald + Hunter Gold + Electric Cyan + 5-Grade Sync)** reusable UI component kit (`UIThemeTokens`, `UITheme`, `PopButton`, `ModalShell`, `GradeCard`, `ProgressBar`) and upgrade `IdleHudController.client.luau` from brown dummy visuals to production-grade UI while preserving all responsive invariants.

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Config/UIThemeTokens.luau` (100% pure Luau `--!strict` SSOT color/corner/stroke/gradient/5-grade tokens; zero Roblox globals)
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/UITheme.luau` (thin Roblox `Color3` / `ColorSequence` / `UICorner` / `UIStroke` / `UIGradient` helper built on `UIThemeTokens`)
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/Components/PopButton.luau` (reusable glossy 3D-lip Roblox pop button with hover/press tween & `ResponsiveCanvas.fitText`)
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/Components/ModalShell.luau` (reusable Deep Slate modal window with Hunter Gold ribbon header, Crimson `X` close button, backdrop dim, `<= 1280×860` safe clamp, open/close tween)
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/Components/GradeCard.luau` (reusable 5-grade item/egg/pet slot card synced to `GradeDataSheet` colors with badge pill, icon container, and stat tag)
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/Components/ProgressBar.luau` (reusable glossy beveled bar for Player HP, Boss HP, Combat Gauge, Stun, and PartBreak with smooth fill tween)
- `tests/unit/UIThemeTokens.spec.luau`

### Modify
- `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau` — migrate all placeholder brown panels/buttons to `UITheme` + `PopButton` (keeping exact `ResponsiveUiRules.LOBBY_HUD` bounds, remotes, and `LocalizationKeys` intact).

### Out of Scope (Do NOT touch)
- `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau` geometry invariants (do not break existing `LOBBY_HUD` non-overlap geometry).
- `src/ServerScriptService/` server logic, `.xlsx` data sheets, `src/localization/WildHunter.csv`, `scripts/sync_*.py`, or `TASK-006` combat runtime files.
- Building new gameplay modals (Crafting, Equipment 8-Parts, Boss Settlement) — those will consume `ModalShell` / `GradeCard` / `ProgressBar` in follow-up tickets.

## 3. Reference (Docs & KDS)
- Confirmed visual spec & exact HEX/RGB tokens: `docs/UI_GUIDELINES.md` (Section 6 — Style 1 Deep Slate Action Pop).
- Cross-platform responsive rules: `docs/UI_GUIDELINES.md` (Sections 1–5) and `.agents/skills/responsive-roblox-ui/SKILL.md`.
- 5-Grade master color source: `src/ReplicatedStorage/Shared/Table/GradeDataSheet.txt`.

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Config/UIThemeTokens.luau` (100% Pure Luau)
```luau
export type RgbTuple = {
	r: number,
	g: number,
	b: number,
}

export type ButtonVariant = "Primary" | "Reward" | "Action" | "Danger" | "Neutral"
export type BarVariant = "PlayerHp" | "BossHp" | "CombatGauge" | "Stun" | "PartBreak"

export type ButtonPalette = {
	top: string,
	mid: string,
	bottom: string,
	lip: string,
	text: string,
}

export type BarPalette = {
	left: string,
	right: string,
	border: string,
}

export type GradeStyle = {
	gradeId: number,
	code: string,
	borderHex: string,
	textHex: string,
}
```
Required exported tables & pure functions:
1. `UIThemeTokens.COLORS`: exact hex strings from `docs/UI_GUIDELINES.md` Section 6.1 (`SurfacePanel = "#141B2D"`, `SurfacePanelTop = "#1D2842"`, `SurfaceCard = "#1E293B"`, `SurfaceInset = "#0F172A"`, `StrokeDark = "#090D16"`, `StrokeRim = "#334155"`, `AccentEmerald = "#22C55E"`, `AccentGold = "#FFB800"`, `AccentCyan = "#06B6D4"`, `AccentCrimson = "#EF4444"`, `AccentAmber = "#F59E0B"`, `AccentOrange = "#FB923C"`, `TextPrimary = "#F8FAFC"`, `TextMuted = "#94A3B8"`).
2. `UIThemeTokens.CORNERS`: `{ modal = 22, panel = 16, button = 16, card = 16, inset = 12, badge = 8 }`.
3. `UIThemeTokens.STROKES`: `{ outer = 3, rim = 2, text = 2, gradeBorder = 3.5 }`.
4. `UIThemeTokens.BUTTONS`: `{ [ButtonVariant]: ButtonPalette }`
   - `Primary`: `{ top = "#4ADE80", mid = "#22C55E", bottom = "#15803D", lip = "#14532D", text = "#FFFFFF" }`
   - `Reward`: `{ top = "#FDE047", mid = "#FFB800", bottom = "#D97706", lip = "#78350F", text = "#FFFFFF" }`
   - `Action`: `{ top = "#67E8F9", mid = "#06B6D4", bottom = "#0E7490", lip = "#164E63", text = "#FFFFFF" }`
   - `Danger`: `{ top = "#FCA5A5", mid = "#EF4444", bottom = "#B91C1C", lip = "#7F1D1D", text = "#FFFFFF" }`
   - `Neutral`: `{ top = "#475569", mid = "#334155", bottom = "#1E293B", lip = "#0F172A", text = "#CBD5E1" }`
5. `UIThemeTokens.BARS`: `{ [BarVariant]: BarPalette }`
   - `PlayerHp`: `{ left = "#15803D", right = "#4ADE80", border = "#475569" }`
   - `BossHp`: `{ left = "#B91C1C", right = "#F87171", border = "#475569" }`
   - `CombatGauge`: `{ left = "#0E7490", right = "#67E8F9", border = "#06B6D4" }`
   - `Stun`: `{ left = "#D97706", right = "#FFB800", border = "#334155" }`
   - `PartBreak`: `{ left = "#EA580C", right = "#FB923C", border = "#334155" }`
6. `UIThemeTokens.GRADES`: array/map for `gradeId` `1..5` matching `GradeDataSheet.txt` (`Common #B8C0CC`, `Rare #3B82F6`, `Epic #A855F7`, `Legendary #F59E0B`, `Mythic #EF4444`).
7. `UIThemeTokens.parseHex(hex: string): RgbTuple?` — parses `"#RRGGBB"` or `"RRGGBB"` (case-insensitive); returns `nil` for invalid length or non-hex chars.
8. `UIThemeTokens.getGradeStyle(gradeId: number): GradeStyle` — clamps/falls back safely to Grade 1 (`Common`) if `gradeId` is out of range, `NaN`, or non-integer.
9. `UIThemeTokens.getButtonPalette(variant: string): ButtonPalette` — falls back to `"Neutral"` for unknown variants.
10. `UIThemeTokens.getBarPalette(variant: string): BarPalette` — falls back to `"PlayerHp"` for unknown variants.

### 4.2 `src/StarterPlayer/StarterPlayerScripts/Client/UI/UITheme.luau`
Thin Roblox adapter:
- `UITheme.color(hex: string): Color3` (uses `UIThemeTokens.parseHex`, falls back to white)
- `UITheme.applyCorner(parent: Instance, radius: number): UICorner`
- `UITheme.applyStroke(parent: Instance, color: Color3, thickness: number, transparency: number?): UIStroke`
- `UITheme.applyVerticalGradient(parent: Instance, topHex: string, midHex: string?, bottomHex: string): UIGradient`
- `UITheme.applyPanelStyle(frame: Frame, options: { corner: number?, rimColor: Color3?, transparency: number? }?)` — sets Deep Slate gradient (`SurfacePanelTop -> SurfacePanel`), `UICorner`, dark outer `UIStroke`, and optional rim border.
- `UITheme.applyGlossOverlay(parent: GuiObject, radius: number, topTransparency: number?): Frame` — non-interactive (`Active = false`, `Selectable = false`) top specular shine frame.

### 4.3 Reusable UI Components (`Client/UI/Components/`)
Every component MUST:
- Use `--!strict`, `ResponsiveCanvas.fitText(...)`, and set `AutoLocalize = false` on all text elements.
- Never hardcode player-facing strings (all text passed in by caller from `Localization.getText(LocalizationKeys.*)`).
- Return a clean handle with `:destroy()` that disconnects all internal connections and cancels active tweens cleanly.

1. **`PopButton.luau`**:
   ```luau
   export type PopButtonOptions = {
   	name: string,
   	parent: Instance,
   	size: UDim2,
   	position: UDim2?,
   	anchorPoint: Vector2?,
   	layoutOrder: number?,
   	variant: UIThemeTokens.ButtonVariant?,
   	text: string?,
   	maxTextSize: number?,
   	minTextSize: number?,
   	cornerRadius: number?,
   	onActivated: (() -> ())?,
   }
   export type PopButtonHandle = {
   	root: Frame,
   	button: TextButton,
   	setText: (self: PopButtonHandle, text: string) -> (),
   	setVariant: (self: PopButtonHandle, variant: UIThemeTokens.ButtonVariant) -> (),
   	setEnabled: (self: PopButtonHandle, enabled: boolean) -> (),
   	destroy: (self: PopButtonHandle) -> (),
   }
   ```
   - Renders 3D bottom lip frame (`+5px` offset) + glossy main `TextButton` face + dark text stroke.
   - Animates press-down (`+3px` Y shift via `TweenService`, `0.07s`) on `MouseButton1Down` and rebounds on `MouseButton1Up`/`MouseLeave`.

2. **`ModalShell.luau`**:
   ```luau
   export type ModalShellOptions = {
   	name: string,
   	parent: Instance, -- ResponsiveCanvas handle.root
   	width: number,    -- clamped to <= 1280 design px
   	height: number,   -- clamped to <= 860 design px
   	title: string,
   	badgeText: string?,
   	onClose: (() -> ())?,
   }
   export type ModalShellHandle = {
   	backdrop: Frame,
   	window: Frame,
   	content: Frame,
   	setTitle: (self: ModalShellHandle, title: string) -> (),
   	setBadge: (self: ModalShellHandle, badgeText: string?) -> (),
   	open: (self: ModalShellHandle) -> (),
   	close: (self: ModalShellHandle) -> (),
   	isOpen: (self: ModalShellHandle) -> boolean,
   	destroy: (self: ModalShellHandle) -> (),
   }
   ```
   - Deep Slate outer window + Hunter Gold ribbon header bar + Crimson `X` close `PopButton` + dim backdrop (`BackgroundTransparency = 0.45`, click-outside closes modal).
   - Clamps `width <= 1280` and `height <= 860` per `docs/UI_GUIDELINES.md` Section 2.

3. **`GradeCard.luau`**:
   ```luau
   export type GradeCardOptions = {
   	name: string,
   	parent: Instance,
   	size: UDim2?,
   	layoutOrder: number?,
   	gradeId: number,
   	gradeLabel: string,
   	title: string,
   	statText: string?,
   	onActivated: (() -> ())?,
   }
   export type GradeCardHandle = {
   	root: GuiObject,
   	iconImage: ImageLabel,
   	setGrade: (self: GradeCardHandle, gradeId: number, gradeLabel: string) -> (),
   	setTitle: (self: GradeCardHandle, title: string) -> (),
   	setStatText: (self: GradeCardHandle, statText: string?) -> (),
   	destroy: (self: GradeCardHandle) -> (),
   }
   ```
   - Renders Deep Slate card + colored rarity border & top badge pill from `UIThemeTokens.getGradeStyle(gradeId)` + `iconImage` slot compatible with `ItemIconUtil.apply` / `MonsterIconUtil.apply`.

4. **`ProgressBar.luau`**:
   ```luau
   export type ProgressBarOptions = {
   	name: string,
   	parent: Instance,
   	size: UDim2,
   	position: UDim2?,
   	anchorPoint: Vector2?,
   	layoutOrder: number?,
   	variant: UIThemeTokens.BarVariant?,
   	initialRatio: number?, -- clamped [0, 1]
   }
   export type ProgressBarHandle = {
   	root: Frame,
   	setRatio: (self: ProgressBarHandle, ratio: number, instant: boolean?) -> (),
   	setVariant: (self: ProgressBarHandle, variant: UIThemeTokens.BarVariant) -> (),
   	destroy: (self: ProgressBarHandle) -> (),
   }
   ```
   - Clamps `ratio` safely for `NaN`, `< 0`, `> 1`; tweens fill width smoothly (`0.15s Quad Out`) unless `instant == true`.

### 4.4 `IdleHudController.client.luau` Production Upgrade
- Keep exact `ResponsiveUiRules.LOBBY_HUD` positions/sizes and all remote/localization behavior unchanged.
- Replace brown placeholder styling with **Style 1**:
  - `TopStatusStrip`: `UITheme.applyPanelStyle` (Deep Slate `#141B2D` + subtle slate rim `#334155`, Gold/Cyan accented stat chips with crisp dark text stroke).
  - `OfflineReward` banner: Hunter Gold gradient ribbon with dark stroke.
  - `BottomLeftGold`: Deep Slate currency pill + Hunter Gold coin icon frame + bright gold `#FDE047` BigNumber amount + muted rate text.
  - `RightActionRail`: Replace raw `makeButton` with `PopButton.create(...)`:
    - `PlaceEgg`: `"Primary"` (Emerald)
    - `HatchEgg`: `"Reward"` (Gold)
    - `UpgradePen`: `"Action"` (Cyan)
    - `UpgradeDummy`: `"Action"` (Cyan)
    - `HitDummy`: `"Primary"` (Emerald)
    - `TogglePvp`: dynamically switches between `"Danger"` (`PVP ON`, Crimson) and `"Neutral"` (`PVP OFF`, Slate) via `pvpButton:setVariant(...)`!
- Ensure `cleanup()` destroys every `PopButton` handle cleanly.

## 5. Edge Cases to Cover in Tests (`tests/unit/UIThemeTokens.spec.luau`)
1. `parseHex` accepts `"#141B2D"`, `"141b2d"`, `"#ffffff"` and returns `nil` for `""`, `"#12345"`, `"#GGGGGG"`, `"#1234567"`.
2. Every hex entry across `COLORS`, `BUTTONS`, `BARS`, and `GRADES` parses to valid RGB `[0..255]`.
3. **SSOT Table Sync Test**: Reads real `src/ReplicatedStorage/Shared/Table/GradeDataSheet.txt` via `CsvParser` and asserts that `UIThemeTokens.getGradeStyle(id).borderHex` matches `GradeDataSheet.ColorHex` (case-insensitive) for all 5 grades (`1..5`)!
4. `getGradeStyle` handles `0`, `-1`, `99`, `0/0` (`NaN`) safely by falling back to Grade 1 (`Common`).
5. `getButtonPalette("Unknown")` and `getBarPalette("Unknown")` fall back cleanly without throwing.

## 6. Acceptance Criteria (Automated Tests Only)
- [ ] `UIThemeTokens.luau` is 100% pure Luau with `--!strict` (zero Roblox globals).
- [ ] `tests/unit/UIThemeTokens.spec.luau` passes and proves 100% hex parity with `GradeDataSheet.txt`.
- [ ] `UITheme.luau`, `PopButton.luau`, `ModalShell.luau`, `GradeCard.luau`, `ProgressBar.luau`, and updated `IdleHudController.client.luau` pass `stylua`, `selene`, and `rojo sourcemap default.project.json --output NUL` with exit code `0`.
- [ ] Zero hardcoded player-facing UI strings; all text uses `ResponsiveCanvas.fitText` + `AutoLocalize = false`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.
