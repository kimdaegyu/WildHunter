# TASK-237: UI Polish v2 Pure Tokens & Motion/Blur Rules (`UIThemeTokens` + `UiMotionRules`)

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (1142/1142 tests, verify.ps1 exit 0)
- **Pillar**: Infra

## 1. Goal (1-2 sentences)
Add Deep Slate Action Pop v2 additive design tokens (display typography, text gradients, per-modal signature header themes, motion/blur constants) to `UIThemeTokens` and create a 100% pure-Luau `UiMotionRules` module governing ref-counted modal blur, hover/press scale targets, and sheen/SFX cooldowns.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Config/UIThemeTokens.luau` (additive tokens + lookup helpers only)
- `src/ReplicatedStorage/Shared/Rules/UiMotionRules.luau` (new pure module)
- `tests/unit/UIThemeTokens.spec.luau` (append tests for new tokens)
- `tests/unit/UiMotionRules.spec.luau` (new unit test spec)

### Out of Scope (Do NOT touch)
- Existing `COLORS`, `CORNERS`, `STROKES`, `BUTTONS`, `BARS`, `ORBS`, `PVP_BADGE`, `GRADES` values in `UIThemeTokens` (existing tests assert exact hex/number values)
- Any Client UI controllers, `UITheme.luau`, `PopButton.luau`, `ModalShell.luau` (handled in `TASK-238`)
- `SoundDataSheet.xlsx`, `assets/ui/`, `ServerStorage/Prefabs/*`, `default.project.json`

## 3. Reference (Optional — KDS Reuse)
- None (pure WildHunter UI theme SSOT).

## 4. Specification & Data Contracts

### 4.1 Additive Tokens in `UIThemeTokens.luau`
Add the following frozen tables and pure lookup functions WITHOUT changing any existing exports:

```luau
export type TextGradientKey = "Gold" | "Exp" | "Friend" | "Mythic" | "Legendary" | "Epic" | "Rare" | "Primary" | "Danger"
export type TextGradientPalette = {
	top: string,
	bottom: string,
	stroke: string,
	shadow: string,
}

export type ModalThemeKey = "Gear" | "Skills" | "Beasts" | "Cages" | "Dungeon" | "Settings" | "Reward"
export type ModalThemePalette = {
	headerTop: string,
	headerBottom: string,
	accentHex: string,
	stripeHex: string,
	stripeTransparency: number,
	rimHex: string,
}
```

- **`UIThemeTokens.FONTS`**:
  - `display = "FredokaOne"` (primary numbers, modal titles, HUD button labels)
  - `headline = "GothamBlack"` (dense uppercase section headers / Korean fallback-safe heavy labels)
  - `body = "GothamBold"` (descriptions, stat rows, tooltips)
- **`UIThemeTokens.TEXT_GRADIENTS`** (Deep Slate Action Pop v2 — high saturation top-to-bottom):
  - `Gold`: `{ top = "#FFF066", bottom = "#F59E0B", stroke = "#090D16", shadow = "#451A03" }`
  - `Exp`: `{ top = "#F5D0FE", bottom = "#C026D3", stroke = "#090D16", shadow = "#3B0764" }`
  - `Friend`: `{ top = "#86EFAC", bottom = "#16A34A", stroke = "#090D16", shadow = "#052E16" }`
  - `Mythic`: `{ top = "#FCA5A5", bottom = "#DC2626", stroke = "#090D16", shadow = "#450A0A" }`
  - `Legendary`: `{ top = "#FDE68A", bottom = "#D97706", stroke = "#090D16", shadow = "#451A03" }`
  - `Epic`: `{ top = "#E9D5FF", bottom = "#9333EA", stroke = "#090D16", shadow = "#2E1065" }`
  - `Rare`: `{ top = "#BAE6FD", bottom = "#2563EB", stroke = "#090D16", shadow = "#172554" }`
  - `Primary`: `{ top = "#FFFFFF", bottom = "#CBD5E1", stroke = "#090D16", shadow = "#020617" }`
  - `Danger`: `{ top = "#FECACA", bottom = "#EF4444", stroke = "#090D16", shadow = "#450A0A" }`
- **`UIThemeTokens.MODAL_THEMES`** (signature header themes on Deep Slate body):
  - `Gear`: `{ headerTop = "#0EA5E9", headerBottom = "#0369A1", accentHex = "#38BDF8", stripeHex = "#E0F2FE", stripeTransparency = 0.84, rimHex = "#38BDF8" }`
  - `Skills`: `{ headerTop = "#F59E0B", headerBottom = "#B45309", accentHex = "#FDE047", stripeHex = "#FEF3C7", stripeTransparency = 0.84, rimHex = "#FBBF24" }`
  - `Beasts`: `{ headerTop = "#F97316", headerBottom = "#C2410C", accentHex = "#FDBA74", stripeHex = "#FFEDD5", stripeTransparency = 0.84, rimHex = "#FB923C" }`
  - `Cages`: `{ headerTop = "#10B981", headerBottom = "#047857", accentHex = "#6EE7B7", stripeHex = "#D1FAE5", stripeTransparency = 0.84, rimHex = "#34D399" }`
  - `Dungeon`: `{ headerTop = "#DC2626", headerBottom = "#7F1D1D", accentHex = "#FCA5A5", stripeHex = "#FEE2E2", stripeTransparency = 0.84, rimHex = "#EF4444" }`
  - `Settings`: `{ headerTop = "#475569", headerBottom = "#1E293B", accentHex = "#94A3B8", stripeHex = "#E2E8F0", stripeTransparency = 0.88, rimHex = "#64748B" }`
  - `Reward`: `{ headerTop = "#FACC15", headerBottom = "#CA8A04", accentHex = "#FEF08A", stripeHex = "#FEF9C3", stripeTransparency = 0.82, rimHex = "#FDE047" }`
- **`UIThemeTokens.MOTION`**:
  - `blurSize = 14`, `blurInSec = 0.18`, `blurOutSec = 0.14`
  - `modalOpenScale = 0.90`, `modalOpenSec = 0.22`, `modalCloseScale = 0.94`, `modalCloseSec = 0.12`
  - `hoverScale = 1.04`, `pressScale = 0.94`, `hoverSec = 0.08`, `pressSec = 0.06`
  - `sheenDurationSec = 0.55`, `sheenCooldownSec = 1.2`, `hoverSfxCooldownSec = 0.06`
- **Lookup functions**:
  - `UIThemeTokens.getTextGradient(key: string): TextGradientPalette` (unknown/non-string falls back to `TEXT_GRADIENTS.Primary`)
  - `UIThemeTokens.getModalTheme(key: string): ModalThemePalette` (unknown/non-string falls back to `MODAL_THEMES.Settings`)

### 4.2 Pure `UiMotionRules.luau`
100% pure Luau (NO `game`, `workspace`, `os.clock`, `math.random`, `task`). Use sibling dual-import if importing `UIThemeTokens`:
```luau
local loadModule = require :: any
local UIThemeTokens = if script then require((script.Parent.Parent :: any).Config.UIThemeTokens) else loadModule("../Config/UIThemeTokens")
```
Exported types & functions:
```luau
export type BlurLedger = {
	owners: { [string]: boolean },
	count: number,
}

export type InteractiveState = {
	enabled: boolean,
	hovered: boolean,
	pressed: boolean,
	reducedVfx: boolean?,
}

function UiMotionRules.createBlurLedger(): BlurLedger
function UiMotionRules.setBlurOwner(ledger: BlurLedger, ownerId: string, active: boolean): boolean -- returns true if active count crossed 0 <-> >0
function UiMotionRules.clearBlurLedger(ledger: BlurLedger): boolean -- returns true if count was > 0
function UiMotionRules.computeBlurTarget(ledger: BlurLedger, reducedVfx: boolean): number -- returns 0 when reducedVfx or count == 0, else UIThemeTokens.MOTION.blurSize
function UiMotionRules.computeInteractiveScale(state: InteractiveState): number -- disabled => 1.0; pressed => pressScale (or 0.97 when reducedVfx); hovered => hoverScale (or 1.0 when reducedVfx); idle => 1.0
function UiMotionRules.canTriggerCooldown(lastTriggeredAt: number?, nowSec: number, cooldownSec: number): boolean
```

- **Rules & Edge Cases**:
  1. `setBlurOwner` ignores empty/non-string `ownerId` and returns `false`; calling `setBlurOwner(ledger, "A", true)` twice MUST keep `count == 1` (idempotent per owner); releasing an unknown owner MUST NOT drop `count < 0`.
  2. Two overlapping modals (`"Equipment"` and `"Confirm"`) keep blur active until BOTH release (`count == 0`).
  3. `canTriggerCooldown` handles `nil` `lastTriggeredAt` (`true`), non-finite `nowSec`/`cooldownSec` (`false`), negative `cooldownSec` (clamp to `0`), and `nowSec < lastTriggeredAt` (clock rewind -> `true`).

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/UIThemeTokens.spec.luau` verifies every new `TEXT_GRADIENTS` and `MODAL_THEMES` hex parses to valid RGB, fallback keys work, and all existing token assertions remain untouched.
- [x] `tests/unit/UiMotionRules.spec.luau` covers idempotent ref-counting, multi-modal overlap, `clearBlurLedger`, `reducedVfx` blur suppression (`0`), `computeInteractiveScale` across all states, and `canTriggerCooldown` edge cases (`nil`, NaN/Inf, rewind).
- [x] Zero Roblox engine globals inside `UIThemeTokens.luau` and `UiMotionRules.luau`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`). 1142/1142 tests.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-237.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter UiMotion -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-237.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
