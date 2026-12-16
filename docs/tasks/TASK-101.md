# TASK-101: Final HUD Polish — Steady Orbs, Global Mobile Text-Fit Guard, Beveled EXP Bar & Tighter PC Orb Spacing

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Infra

## 1. Goal (1-2 sentences)
Resolve the final 4 HUD polish findings from live PC & Mobile playtests: stop idle HP/Energy orb bobbing when values are unchanged, eliminate truncated banners/buttons on Mobile and PC (Return-to-Lobby, Carry-Cage bar, etc.) via a global `ResponsiveCanvas.fitText` floor fix, upgrade the Hunter EXP bar from repeating horizontal yellow stripes to a sleek vertically beveled Diablo-style bar, and tighten PC HP/Energy orb horizontal spacing around the 4 skill buttons.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Core/ResponsiveCanvas.luau` (clamp `UITextSizeConstraint.MinTextSize` safely for mobile `~0.36×` scaling inside `fitText`)
- `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau` (tighten `COMBAT_HUD.pcBarWidth` from `780` to **`664`** so Left HP Orb & Right Energy Orb hug the 4 skill slots closely on PC with zero dead gap; widen `LOBBY_HUD.carryBarWidth` slightly if needed)
- `src/ReplicatedStorage/Shared/Rules/DiabloHudRules.luau` (keep `computeLiquidWaveOffset` returning `0` or mark idle wobble disabled so steady orbs never drift; keep existing exports intact)
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/Components/DiabloHudBar.luau` (remove idle orb wave oscillation while preserving smooth change easing/trails; replace per-segment horizontal yellow EXP gradient with a unified recessed dark track + cohesive vertically-beveled warm amber-gold segments; center and hug Left HP Orb & Right Energy Orb tightly around the 4 skill slots in PC mode)
- `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau` (fix `CarryCageBar` label & `PlaceInPen` / `StoreInBag` buttons so full localized text fits cleanly on both Mobile & PC without truncating to `"Carrying:"`, `"Plac"`, `"Stor"`, `"Place in"`, `"Store in"`)
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau` (ensure `clearReturnBanner` / "Returning to Lobby" banner and top-left `Return to Lobby` / `OpenParty` buttons never truncate on Mobile or PC)
- `tests/unit/ResponsiveUiRules.spec.luau` & `tests/unit/DiabloHudRules.spec.luau` (update assertions for `pcBarWidth = 664` and steady-state zero orb wobble)

### Out of Scope (Do NOT touch)
- Do NOT modify `ItemDataSheet.xlsx`, `assets/atlases/*`, `HudIconsSlots.luau`, `HudIconsPages.luau`, or `WildHunter.csv`.
- Do NOT touch `SettingsController.client.luau`, `PenRosterController.client.luau`, or `EquipmentHudController.client.luau` (already verified clean in playtest screenshots).
- Do NOT touch any `ServerScriptService/` modules or combat damage/economy rules.

## 3. Reference
- Mobile `MinTextSize` root cause documented in `docs/UI_GUIDELINES.md` Section 3.
- Approved tight PC Diablo bar proportion: `hud_concept_pc_1080p` (orbs hugging the 4 skill slots with ~18–24px inner gap).

## 4. Specification & Data Contracts

### 4.1 Item 1 — Steady HP & Energy Orbs When Unchanged (`DiabloHudBar.luau` + `DiabloHudRules.luau`)
- **Problem**: `computeLiquidWaveOffset` oscillated partial HP and Energy orbs continuously (`sin(t * 3.2) * 0.009`) even when neither HP nor Energy was changing.
- **Required Fix**:
  1. In `DiabloHudBar.luau`, feed **`hpVisual`** and **`energyVisual`** directly into `applyLiquidFill` and `updateMeniscus` — **NO sinusoidal idle wobble**!
  2. When `hpVisual == hpTarget` and `energyVisual == energyTarget` (no active change), the liquid level and meniscus strip remain **100% still and rock-steady**.
  3. Preserve smooth exponential easing (`stepExpSmooth`) whenever HP or Energy actually changes, preserve the HP damage-trail ghost layer, preserve the glowing circular chord meniscus strip, and preserve the low-HP (`< 30%`) & full-Energy (`100%`) outer rim pulses.
  4. In `DiabloHudRules.luau`, update `computeLiquidWaveOffset(_fillRatio: number, _timeSec: number): number` to return `0` (preserving export signature compatibility while guaranteeing zero steady-state drift) and update `tests/unit/DiabloHudRules.spec.luau`.

### 4.2 Item 2 — Fix Mobile & PC Text Truncation Globally (`ResponsiveCanvas.luau`, `IdleHudController.client.luau`, `DungeonHudController.client.luau`)
- **Root Cause**: Roblox evaluates `UITextSizeConstraint.MinTextSize` in **final screen pixels** after `UIScale`, so passing `minDesignSize = 16..20` across controllers forces `20px` screen text inside scaled-down mobile buttons/banners, truncating `"Carrying: Wyvern Capture Cage"`, `"Place in Pen"`, `"Store in Bag"`, and `"Returning to Lobby..."`!
- **Required Fixes**:
  1. **`ResponsiveCanvas.fitText(label, maxDesignSize, minDesignSize?)`**:
     - Clamp `constraint.MinTextSize = math.clamp(minDesignSize or 6, 4, 8)` (hard ceiling `8` screen px!) so `TextScaled = true` can ALWAYS shrink text cleanly on `~0.36×` mobile phones while still rendering at full `maxDesignSize` on PC (`1080p` / `1440p` / `4K`)!
  2. **`IdleHudController.client.luau` (`CarryCageBar`)**:
     - Set `carryLabel.TextWrapped = false` (single-line auto-fit so long cage names never wrap onto a clipped 2nd line) with `minTextSize = 6`, `maxTextSize = 22`.
     - Widen `carryPlaceButton` and `carryStoreButton` to `168 × 44` (`rightOffset = -182` and `-8`), `minTextSize = 6`, `maxTextSize = 22`, and set `carryLabel.Size = UDim2.new(1, -372, 1, 0)` (with `LOBBY_HUD.carryBarWidth = 720`, verified zero overlap in `ResponsiveUiRules.spec.luau`) so `"Carrying: Wyvern Capture Cage"`, `"Place in Pen"`, and `"Store in Bag"` (plus their Korean translations) render in full on BOTH Mobile and PC!
  3. **`DungeonHudController.client.luau` (Return-to-Lobby Banner & Buttons)**:
     - Verify `clearReturnBanner` ("Returning to Lobby in Xs" / "로비로 돌아갑니다") and `menuButton` / `openPartyButton` / `partyOpenBadge` all use `TextWrapped = false`, clean horizontal padding (`14px`), and `minTextSize = 6` (never clipping on Mobile phones or PC).

### 4.3 Item 3 — Premium Vertically Beveled Hunter EXP Bar (`DiabloHudBar.luau`)
- **Problem**: Applying horizontal `UIGradient(Rotation = 0)` (`#D97706 -> #FDE047`) individually inside each of the 10 tiny segments created a low-quality repeating dark/bright sawtooth stripe pattern.
- **Required Fix** (in `makeExpCluster()` inside `DiabloHudBar.luau`):
  1. Wrap the 10 segments inside a sleek unified **recessed dark track frame (`ExpTrack`)**:
     - `BackgroundColor3 = color("#0B1120")`, `UICorner(0, 6)`, `UIStroke` outer `#090D16` (`2px`), internal padding `2px` top/bottom/left/right.
  2. Style each of the 10 filled segment bars (`Fill`) with a **cohesive vertical metallic bevel** (`Rotation = 90`, **NOT** `Rotation = 0`!):
     - `ColorSequence.new({ ColorSequenceKeypoint.new(0, color("#FDE68A")), ColorSequenceKeypoint.new(0.22, color("#F59E0B")), ColorSequenceKeypoint.new(0.78, color("#D97706")), ColorSequenceKeypoint.new(1, color("#92400E")) })`
     - Remove any horizontal left-to-right per-segment color sweep so all filled segments form one unified, sculpted, Diablo-4-quality warm amber bar!
  3. Keep `2px` crisp dark dividers (`#0B1120`) between segments and a subtle `1px` bright top gloss highlight (`#FFFBEB`, `BackgroundTransparency = 0.65`) along the top edge of filled segments, plus the clean `2px` leading-edge glow tip ONLY on the active partially filled segment (`0 < partial < 1`).
  4. Keep the gold-rimmed diamond Level badge flush at the left end of `ExpTrack`, vertically centered on the track.

### 4.4 Item 4 — Tighten PC HP & Energy Orb Alignment Around the 4 Skill Slots (`ResponsiveUiRules.luau` + `DiabloHudBar.luau`)
- **Problem**: `COMBAT_HUD.pcBarWidth = 780` left ~`83px` of empty dark dead space on both the left and right sides between the 4 skill buttons (`350px` wide) and the two orbs (`132px` each).
- **Required Fix**:
  1. Update `ResponsiveUiRules.COMBAT_HUD.pcBarWidth` from `780` to **`664`** (and `hotbarWidth = 664`), keeping `pcBarHeight = 148`, `touchBarWidth = 540`, `touchBarHeight = 136`.
     - Geometry breakdown for PC (`664px` total):
       - Left HP Orb: `x = 0..132` (`132×132`)
       - Inner center span between orb inner rims: `132..532` (`400px` total)
       - 4 Skill Slots (`4 × 80 + 3 × 10 = 350px`): centered horizontally inside `664px` (`x = 157..507`), leaving a crisp, balanced **`25px` breathing margin** between the Left HP Orb ↔ `Q` slot AND `Shift` slot ↔ Right Energy Orb!
       - `HousingPanel`: spans cleanly from Left HP Orb center (`x = 66`) to Right Energy Orb center (`w = 664 - 132 = 532`), enclosing the EXP bar + 4 skill slots tightly with zero wasted side margins!
       - `HunterProgress` (Level diamond + 10-segment EXP bar): centered directly above the 4 skill slots (`width = 366px`, diamond overlapping left end cleanly next to HP orb rim, right end aligned flush with the right edge of the `Shift` slot / left rim of the Energy Orb!).
       - Right Energy Orb: `x = 532..664` (`132×132`), with the circular Lobby `PVP` toggle cleanly nestled on its bottom-left rim without colliding with the `Shift` skill slot (`pvpButton` center at `x = 532 + 12 = 544`, radius `26` -> left edge `518 > 507`, `11px` clean gap from `Shift`!).
  2. Update `tests/unit/ResponsiveUiRules.spec.luau` for `pcBarWidth = 664` and `carryBarWidth = 720`, confirming zero overlap across all 10 device profiles.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `DiabloHudRules.computeLiquidWaveOffset` returns `0` and `DiabloHudBar.luau` applies no idle oscillation when HP/Energy are steady.
- [x] `ResponsiveCanvas.fitText` enforces `constraint.MinTextSize <= 8` so no scaled mobile text can force oversized clipping.
- [x] `DiabloHudBar.luau` EXP segments use vertical bevel (`Rotation = 90`) inside a unified dark recessed track (zero `Rotation = 0` per-segment horizontal yellow gradients).
- [x] `ResponsiveUiRules.COMBAT_HUD.pcBarWidth == 664` and all 10 device profiles pass zero-overlap assertions in `tests/unit/ResponsiveUiRules.spec.luau`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content-check + `lune`).

## 7. Completion Note
Steady orbs no longer bob. `fitText` clamps the screen-pixel floor to 8. The EXP bar is one recessed track with a vertical amber bevel. PC combat bar is 664 wide and the carry bar is 720. Bar heights stay 144 / 132. `verify.ps1`: `PASS 621/621 (75 files)`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-101.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT edit .xlsx files, assets/atlases/*, SettingsController, PenRosterController, or EquipmentHudController.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
