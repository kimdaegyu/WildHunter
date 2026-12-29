# TASK-238: Client UI Polish Engine (`UiMotion` + `ModalBlur` + Gradient Text + Elastic Components)

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (1142/1142 tests, verify.ps1 exit 0)
- **Pillar**: Infra
- **Depends On**: `TASK-237`

## 1. Goal (1-2 sentences)
Implement the client-side `UiMotion` adapter (`Lighting.BlurEffect` depth-of-field blur, `EasingStyle.Back` elastic modal pop-in, hover/press scale punch, diagonal sheen sweep) and upgrade `UITheme`, `ModalShell`, `PopButton`, `GradeCard`, and bottom-left currency readouts with gradient+shadow typography and responsive tactile motion.

## 2. Scope & Files
### Create / Modify
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/UiMotion.luau` (new client adapter)
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/UITheme.luau` (add `applyGradientText`, `resolveFont`, `applyHeaderTheme`)
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/Components/PopButton.luau` (scale punch, sheen sweep, built-in `UiHover`/`UiClick` SFX hooks)
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/Components/ModalShell.luau` (9-Slice `PanelModal`, `EasingStyle.Back` UIScale pop-in, `UiMotion.setBlurOwner`, optional `themeKey`, `UiOpen`/`UiClose` SFX)
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/Components/GradeCard.luau` (hover scale `1.04x` + `UiHover` on `createSlot`)
- `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau` (apply `UITheme.applyGradientText` + display font to bottom-left `Gold`, `EXP`, `Friend` labels)
- `src/StarterPlayer/StarterPlayerScripts/Client/EquipmentHudController.client.luau` (wire `UiMotion.setBlurOwner("EquipmentModal", open)` + Back pop-in on open)
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/PenModalView.luau` (wire `UiMotion.setBlurOwner("PenModal", open)` + Back pop-in on open + ensure `UIStroke` on primary labels)

### Out of Scope (Do NOT touch)
- `SoundDataSheet.xlsx` / `SoundDataSheet.txt` (handled in `TASK-239`; calling `SoundManager.playCue("UiHover")` is safe because `SoundManager` stays silent for missing cues)
- Left HUD rail layout redesign (`Equipment/Skills/BM` square icon cards) and Boss HP bar redesign (handled in `TASK-241`)
- Per-modal tab/protruding-icon layout overhauls (handled in `TASK-242`)
- `ResponsiveUiRules.luau` layout rectangles, `ServerStorage/Prefabs/*`, `default.project.json`

## 3. Reference (Optional — KDS Reuse)
- None.

## 4. Specification & Data Contracts

### 4.1 `UiMotion.luau` (`Client/UI/UiMotion.luau`)
```luau
export type SheenHandle = {
	trigger: (self: SheenHandle) -> (),
	destroy: (self: SheenHandle) -> (),
}

function UiMotion.setBlurOwner(ownerId: string, active: boolean): ()
function UiMotion.clearAllBlur(): ()
function UiMotion.playModalOpen(window: GuiObject, scaleNode: UIScale?): UIScale
function UiMotion.playModalClose(window: GuiObject, scaleNode: UIScale?, onComplete: (() -> ())?): UIScale
function UiMotion.tweenScale(target: UIScale, goalScale: number, duration: number, easing: Enum.EasingStyle?): Tween
function UiMotion.createSheenOverlay(parent: GuiObject, cornerRadius: number?): SheenHandle
function UiMotion.tryPlayHoverSfx(): ()
```
- **Modal Blur (`Lighting.BlurEffect`)**:
  - Lazily creates/reuses a single `BlurEffect` named `"WildHunterModalBlur"` under `Lighting` (`Enabled = false`, `Size = 0`).
  - Uses `UiMotionRules.createBlurLedger()` + `UiMotionRules.setBlurOwner` + `UiMotionRules.computeBlurTarget(ledger, ClientSettingsStore.get().reducedVfx)`.
  - Subscribes once to `ClientSettingsStore.onChanged` so toggling `reducedVfx` ON while a modal is open immediately tweens blur back to `0` and disables `BlurEffect`.
  - When `target <= 0`, tweens `Size` to `0` (`blurOutSec`) and sets `Enabled = false` on completion.
- **Elastic Modal Pop-In**:
  - Uses a child `UIScale` named `"MotionScale"` on `window` (never mutating `window.Size`, so responsive resize listeners stay intact!).
  - Open: starts at `UIThemeTokens.MOTION.modalOpenScale` (`0.90`) -> tweens to `1.0` with `Enum.EasingStyle.Back, Enum.EasingDirection.Out` (`modalOpenSec = 0.22`). When `reducedVfx == true`, uses `Quad` (`0.12s`).
  - Close: tweens `MotionScale.Scale` to `modalCloseScale` (`0.94`) with `Quad, In` (`0.12s`), invoking `onComplete` only if not superseded by a newer open token.
- **Sheen Sweep (`createSheenOverlay`)**:
  - Creates a `ClipsDescendants = true` transparent host frame inside `parent` with a rotated (`25 deg`) translucent white gradient bar that sweeps `X: -0.4 -> 1.4` over `sheenDurationSec` when `trigger()` is called (rate-limited by `UiMotionRules.canTriggerCooldown(..., sheenCooldownSec)`; no-op when `reducedVfx == true`).
- **Hover SFX (`tryPlayHoverSfx`)**:
  - Uses `UiMotionRules.canTriggerCooldown` (`hoverSfxCooldownSec = 0.06`) before calling `SoundManager.playCue("UiHover")`.

### 4.2 `UITheme.luau` Additions
```luau
function UITheme.resolveFont(role: "display" | "headline" | "body"): Enum.Font
function UITheme.applyGradientText(
	label: TextLabel | TextButton,
	preset: UIThemeTokens.TextGradientKey,
	strokeThickness: number?
): UIGradient
function UITheme.applyHeaderTheme(
	header: GuiObject,
	themeKey: UIThemeTokens.ModalThemeKey
): UIGradient
```
- `resolveFont("display")` returns `Enum.Font.FredokaOne`, `"headline"` returns `Enum.Font.GothamBlack`, `"body"` returns `Enum.Font.GothamBold`.
- `applyGradientText`:
  - Sets `label.TextColor3 = Color3.new(1, 1, 1)` and attaches/replaces vertical `UIGradient` (`Rotation = 90`, `top -> bottom` from `UIThemeTokens.getTextGradient(preset)`).
  - Applies/updates `UIStroke` (`ThemeStroke`, `Color = stroke`, `Thickness = strokeThickness or 3`).
  - Note: Do NOT duplicate child `TextLabel` clones if `label.RichText == true` (to avoid RichText sync drift); rely on crisp `3–3.5px` stroke + vibrant top/bottom gradient.
- `applyHeaderTheme`:
  - Applies `UIThemeTokens.getModalTheme(themeKey)` vertical gradient (`headerTop -> headerBottom`) onto `header`.

### 4.3 Component Upgrades (`PopButton`, `ModalShell`, `GradeCard`)
1. **`PopButton.luau`**:
   - Add optional options fields (backward-compatible): `sheen: boolean?`, `silentSfx: boolean?`, `fontRole: ("display" | "headline" | "body")?`.
   - Attach a `UIScale` (`ButtonScale`) to `mover`:
     - Hover: `UiMotion.tweenScale(scale, UiMotionRules.computeInteractiveScale(...), hoverSec, Enum.EasingStyle.Back)` + `UiMotion.tryPlayHoverSfx()` (unless `silentSfx == true`) + trigger sheen if `options.sheen == true`.
     - Press (`MouseButton1Down`): squash to `pressScale` (`0.94`) + `PRESS_OFFSET` (`3px`).
     - Release/Leave: spring back smoothly.
     - `Activated`: plays `SoundManager.playCue("UiClick")` unless `silentSfx == true` (existing caller click SFX won't clip thanks to `SoundDataSheet` cooldown).
   - Default button font uses `UITheme.resolveFont(options.fontRole or "display")` with `UIStroke.Thickness = 2.5`.
   - Clean up all tweens, sheen handle, and connections in `destroy()`.
2. **`ModalShell.luau`**:
   - Add optional `themeKey: UIThemeTokens.ModalThemeKey?` to `ModalShellOptions` (default `"Reward"` when omitted to keep reward modals cohesive, or caller-specified `"Dungeon"`, `"Settings"`, etc.).
   - Render `window` using 9-Slice `PanelModal` (`UITheme.createPanel("Modal", ...)` or `ImageLabel` window with fallback) and `header` using `UITheme.applyHeaderTheme(header, themeKey)`.
   - Replace `window.Size` open/close tween with `UiMotion.playModalOpen` / `UiMotion.playModalClose` + `UiMotion.setBlurOwner("ModalShell:" .. options.name, true/false)`.
   - Play `SoundManager.playCue("UiOpen")` on open and `SoundManager.playCue("UiClose")` on close.
   - CRITICAL: Release blur owner in `closeModal()` AND `destroyHandle()` so destroyed modals can NEVER leave the screen blurred!
3. **`GradeCard.luau`**:
   - In `createSlot`, attach a `UIScale` (`TileScale`) on `root` (or inner icon/frame so `UIGridLayout` cell clipping is avoided — put `TileScale` on `icon` at `1.08x` + brighten rim highlight on hover so grid borders never clip!). Trigger `UiMotion.tryPlayHoverSfx()` on `MouseEnter`. Cancel tweens on `destroy()`.
4. **Bottom-Left Currency (`IdleHudController.client.luau`)**:
   - Apply `UITheme.resolveFont("display")` + `UITheme.applyGradientText`:
     - `goldAmount` -> `"Gold"` (`strokeThickness = 3.5`)
     - `expReadout` -> `"Exp"` (`strokeThickness = 3.5`, keep `RichText = true` for `<font color="#4ADE80">` multiplier badge)
     - `friendText` -> `"Friend"` (`strokeThickness = 3`)
5. **Full-Safe Modals Blur & Pop (`EquipmentHudController.client.luau`, `PenModalView.luau`)**:
   - Call `UiMotion.setBlurOwner("EquipmentModal", true/false)` and `UiMotion.playModalOpen(shellWindow)` when Equipment/Skills modal opens/closes (and release in cleanup).
   - Call `UiMotion.setBlurOwner("PenModal", true/false)` and `UiMotion.playModalOpen(window)` when Beasts/Cages modal opens/closes (and release in `destroy()`).
   - Add `UITheme.applyStroke` (`2px`, `StrokeDark`) to primary bold headers/values in `PenModalView.makeLabel` when appropriate without breaking readability on small captions.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] All connections, tweens, and `UiMotion.setBlurOwner` handles are released cleanly on close/destroy (no stuck `BlurEffect`).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`). 1142/1142 tests.
- [x] No changes to `UIThemeTokens` existing base values or `ResponsiveUiRules` rects.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-238.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter UI -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-238.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
