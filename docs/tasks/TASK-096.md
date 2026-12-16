# TASK-096: HUD Redesign Pure Rules, Orb Theme Tokens & Responsive Layout Contracts

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Infra

## 1. Goal (1-2 sentences)
Establish the 100% pure-Luau foundation for WildHunter's HUD redesign (Diablo-style dual-orb bottom HUD with Mobile Option B compact mode, Roblox TopBar-safe circular Settings icon, mid-right icon-only Beasts button, and borderless bottom-left stat stack) with full Lune anti-overlap verification across Mobile, Tablet, Windowed PC, and 4K PC viewports.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Config/UIThemeTokens.luau` (add `OrbPalette`, `ORBS`, `PVP_BADGE`, `getOrbPalette`, `getWeaponEnergyOrbPalette`, `getPvpBadgePalette`)
- `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau` (update canonical HUD zone sizes/positions & add `computeDiabloCombatHudLayout` for `"Keyboard"` vs `"Touch"` Option B + zero-overlap invariants)
- `src/ReplicatedStorage/Shared/Rules/DiabloHudRules.luau` *(NEW — pure Luau HUD state, orb ratios, 10-segment Hunter EXP, skill cooldown sweep/timer formatting, Lobby PVP toggle state, and Friend Bonus UI rules)*
- `tests/unit/UIThemeTokens.spec.luau` (verify all new orb & PVP hex tokens + weapon fallbacks)
- `tests/unit/ResponsiveUiRules.spec.luau` (verify updated Lobby/Settings/PenRoster/Dungeon/Combat PC & Mobile Option B rects stay inside canvas with zero overlap across all 10 device profiles)
- `tests/unit/DiabloHudRules.spec.luau` *(NEW — unit tests covering happy path + all edge cases)*

### Out of Scope (Do NOT touch)
- Do NOT edit any Roblox client `*.client.luau` controllers or server adapters (handled sequentially in `TASK-097` and `TASK-098`).
- Do NOT edit Excel `.xlsx` tables, localization CSVs, or 3D world systems.
- Do NOT put any Roblox engine globals (`game`, `workspace`, `RunService`, `Color3`, `UDim2`) in any file touched by this ticket.

## 3. Reference
- Confirmed visual guidelines & color tokens: `docs/UI_GUIDELINES.md` Sections 2, 5, and 6.3.
- Existing theme token conventions: `src/ReplicatedStorage/Shared/Config/UIThemeTokens.luau`.

## 4. Specification & Data Contracts

### 4.1 `UIThemeTokens.luau` Additions
Add exported types and frozen palettes matching `docs/UI_GUIDELINES.md` Section 6.3:
```luau
export type OrbVariant = "Health" | "Greatsword" | "Hammer" | "DualBlades" | "Staff"

export type OrbPalette = {
	top: string,
	mid: string,
	bottom: string,
	glow: string,
}

export type PvpBadgePalette = {
	top: string,
	mid: string,
	bottom: string,
	rim: string,
	iconTint: string,
}
```
- Exact hex tokens in `UIThemeTokens.ORBS`:
  - `Health`: `top = "#FCA5A5"`, `mid = "#EF4444"`, `bottom = "#991B1B"`, `glow = "#DC2626"`
  - `Greatsword`: `top = "#FDBA74"`, `mid = "#F97316"`, `bottom = "#B91C1C"`, `glow = "#EF4444"`
  - `Hammer`: `top = "#FEF08A"`, `mid = "#F59E0B"`, `bottom = "#B45309"`, `glow = "#FDE047"`
  - `DualBlades`: `top = "#67E8F9"`, `mid = "#06B6D4"`, `bottom = "#0E7490"`, `glow = "#38BDF8"`
  - `Staff`: `top = "#D8B4FE"`, `mid = "#A855F7"`, `bottom = "#6B21A8"`, `glow = "#C084FC"`
- Exact hex tokens in `UIThemeTokens.PVP_BADGE`:
  - `Off`: `top = "#475569"`, `mid = "#334155"`, `bottom = "#1E293B"`, `rim = "#64748B"`, `iconTint = "#CBD5E1"`
  - `On`: `top = "#FCA5A5"`, `mid = "#EF4444"`, `bottom = "#991B1B"`, `rim = "#F87171"`, `iconTint = "#FFFFFF"`
- Exact `BARS.HunterExp` addition (also add `"HunterExp"` to `BarVariant`):
  - `HunterExp = barPalette("#D97706", "#FDE047", "#78350F")`
- Exported pure lookup functions (nil/unknown inputs fall back safely):
  - `UIThemeTokens.getOrbPalette(variant: string): OrbPalette` (unknown -> `ORBS.Health`)
  - `UIThemeTokens.getWeaponEnergyOrbPalette(weaponType: string?): OrbPalette` (unknown/nil -> `ORBS.Greatsword`)
  - `UIThemeTokens.getPvpBadgePalette(enabled: boolean): PvpBadgePalette`

### 4.2 `ResponsiveUiRules.luau` Layout Updates
Keep all existing exported type/function names backward-compatible while updating canonical design-pixel rectangles (`1920 × 1080` virtual canvas) to match the confirmed HUD redesign:
1. **Top-Left Roblox TopBar Reserve & Circular Settings Gear (`SETTINGS_HUD`)**:
   - Move `SETTINGS_HUD` open button from top-right to top-left directly right of the standard Roblox Unibar (`topLeftReserveWidth = 220`, `topLeftMarginY = 10`, `buttonSize = 56`, so virtual rect is `x = 220, y = 10, w = 56, h = 56`). Keep `modalWidth = 760, modalHeight = 680`.
2. **Top-Center Open Sky (`LOBBY_HUD`)**:
   - Remove the permanent `TopStatusStrip` visual height (`topStatusHeight = 0` or mark `topStatus` as zero-height anchor `{ x = w/2, y = 14, w = 0, h = 0 }` — OR keep `offlineBanner` starting cleanly at `y = 14`, `dummyAutoBanner` / `carryBar` at `y = 76` so transient banners hug the clean top edge without an awkward empty gap!).
   - Update `LOBBY_HUD` bottom-left stat stack (`bottomLeftStats` / legacy alias `bottomLeftGold`): borderless 3-row stack `w = 260, h = 164` anchored bottom-left `(24, h - 20 - 164)` in PC mode; add helper `computeBottomLeftStatsRect(metrics: CanvasMetrics, isTouchMode: boolean): Rect` so in `Touch` mode it stays cleanly clear of the bottom-left thumbstick zone (`x = 24`, or shifted to `x = 236` right of the `200×200` thumbstick reserve — verify zero overlap with both the thumbstick reserve AND the compact Mobile Option B Diablo bar!).
   - `rightActionRail`: since `Place Cage`, `Tame Beast`, and `PVP` are removed, keep `rightActionRail` strictly as an optional conditional `CageBag` slot (`w = 88, h = 88`) positioned directly beneath the mid-right `Beasts` button (`y` strictly ending above `0.66 * h` so it never overlaps `mobileJumpZone`!).
3. **Mid-Right Icon-Only `Beasts` Button (`PEN_ROSTER_HUD`)**:
   - Move `PEN_ROSTER_HUD.openButton` from top-left to mid-right (`anchorPoint = (1, 0.5)`, `x = w - 24 - 88`, `y = h * 0.40 - 44`, `w = 88, h = 88`), strictly above `mobileJumpZone` (`y + h < 0.66 * h`) on every device.
4. **Dungeon Top-Left Actions (`DUNGEON_HUD`)**:
   - `DUNGEON_HUD.topLeftAction` (shown ONLY inside Dungeon as `Return to Lobby`; hidden in Lobby) moves below the TopBar safe strip (`topLeftMarginX = 24, topLeftMarginY = 78, topLeftWidth = 220, topLeftHeight = 56`) so it never overlaps Roblox TopBar icons or the circular Settings gear button (`y = 10..66`), and stays well above `EQUIPMENT_HUD.leftMenuRail` (`y >= 0.44 * h - 112`).
5. **Bottom-Center Diablo Dual-Orb HUD (`COMBAT_HUD` — PC Keyboard vs Mobile Touch Option B)**:
   - Add `InputLayoutMode = "Keyboard" | "Touch"`.
   - `COMBAT_HUD`:
     - `bottomMargin = 14`
     - `pcBarWidth = 760`, `pcBarHeight = 144` (full Diablo dual-orb bar: `132×132` left HP orb + `496` center Lv/EXP & 4 skill slots + `132×132` right Energy orb + tucked `50×50` Lobby PVP button)
     - `touchBarWidth = 500`, `touchBarHeight = 132` (**Mobile Option B compact bar**: `118×118` left HP orb + `264` center Lv/EXP bridge with 0 duplicate skill slots + `118×118` right Energy orb + tucked `46×46` Lobby PVP button)
     - Keep legacy fields `hotbarWidth = 760`, `hotbarHeight = 144` synced so existing callers compile cleanly.
     - Add `ResponsiveUiRules.computeCombatHudLayout(metrics: CanvasMetrics, mode: InputLayoutMode?): CombatHudLayout` (defaults to `"Keyboard"` when `mode == nil`; when `mode == "Touch"`, uses `touchBarWidth × touchBarHeight` and guarantees zero overlap between `bottomHotbar`, `touchPad` (`400×330`), `mobileJumpZone` (`440×356`), `bottomLeftStats`, and a `200×200` bottom-left mobile thumbstick reserve on ALL 10 device profiles!).

### 4.3 New Module: `src/ReplicatedStorage/Shared/Rules/DiabloHudRules.luau`
Pure Luau module (`--!strict`, zero Roblox globals):
```luau
export type WeaponOrbType = "Greatsword" | "Hammer" | "DualBlades" | "Staff"
export type DiabloSkillSlotId = "Special" | "Skill1" | "Skill2" | "Dodge"

export type SkillSlotSnapshot = {
	slotId: DiabloSkillSlotId,
	keycap: string,              -- "Q" | "E" | "R" | "Shift"
	cooldownRemainingSec: number,
	cooldownTotalSec: number,
	cooldownRatio: number,       -- 0 = ready, 1 = just triggered
	cooldownText: string,        -- "" when ready; e.g. "2.4s" (<10s) or "12s" (>=10s)
	isUnlocked: boolean,
	unlockLevel: number?,
	isReady: boolean,            -- true when unlocked and cooldown == 0 (and gauge full for Special)
	isSpecialFull: boolean,      -- true ONLY for Special when gauge >= max (triggers golden glow)
}

export type ExpBarState = {
	hunterLevel: number,
	expRatio: number,            -- 0..1 (1.0 when at max level / required <= 0)
	segmentCount: number,        -- always 10
	filledSegments: number,      -- 0..10 whole filled segments
	partialSegmentFill: number,  -- 0..1 fill inside the active partial segment
}

export type LobbyPvpButtonState = {
	visible: boolean,            -- true ONLY when activeFloor == nil or activeFloor <= 0
	enabled: boolean,            -- pvpEnabled == true
	locked: boolean,             -- true when carryingCage or entryBlockReason ~= nil
}

export type FriendBonusDisplay = {
	visible: boolean,            -- true ONLY when bonusPct > 0
	friendCount: number,         -- clamped >= 0
	bonusPct: number,            -- 0, 10, 20, or 30 (max 30)
	text: string,                -- "" when hidden; "+10%" / "+20%" / "+30%" when visible
}
```
Exported pure functions:
1. `DiabloHudRules.computeOrbFillRatio(current: number, maxValue: number): number`
   - Clamps cleanly to `[0, 1]`. Handles `NaN`, `Inf`, `<= 0`, or `maxValue <= 0` safely (returns `0`).
2. `DiabloHudRules.normalizeWeaponType(weaponType: string?): WeaponOrbType`
   - Returns `"Greatsword" | "Hammer" | "DualBlades" | "Staff"`, defaulting unknown/nil to `"Greatsword"`.
3. `DiabloHudRules.computeExpBar(hunterLevel: number, hunterExp: number, requiredExp: number): ExpBarState`
   - `segmentCount = 10`. Clamps `hunterLevel` to integer `>= 1`. When `requiredExp <= 0` (max level), `expRatio = 1`, `filledSegments = 10`, `partialSegmentFill = 0`. Otherwise `expRatio = math.clamp(exp / requiredExp, 0, 1)`, `scaled = expRatio * 10`, `filledSegments = math.floor(scaled)`, `partialSegmentFill = scaled - filledSegments`.
4. `DiabloHudRules.formatCooldownText(remainingSec: number): string`
   - `<= 0` or non-finite -> `""`
   - `< 10` -> `string.format("%.1fs", math.ceil(remainingSec * 10) / 10)` (never shows `"0.0s"` for tiny positive values — minimum `"0.1s"`)
   - `>= 10` -> `string.format("%ds", math.ceil(remainingSec))`
5. `DiabloHudRules.computeSkillSlot(input: { slotId: DiabloSkillSlotId, cooldownRemainingSec: number?, cooldownTotalSec: number?, isUnlocked: boolean?, unlockLevel: number?, gaugeCurrent: number?, gaugeMax: number? }): SkillSlotSnapshot`
   - Canonical keycaps: `Special -> "Q"`, `Skill1 -> "E"`, `Skill2 -> "R"`, `Dodge -> "Shift"`.
   - For `Special`: `isSpecialFull = (gaugeMax > 0 and gaugeCurrent >= gaugeMax - 1e-4)` and `isReady = isUnlocked and isSpecialFull and cooldownRemainingSec <= 0`.
   - For `Skill1`/`Skill2`/`Dodge`: `isReady = isUnlocked and cooldownRemainingSec <= 0`.
6. `DiabloHudRules.computeLobbyPvpButton(activeFloor: number?, pvpEnabled: boolean?, carryingCage: boolean?, entryBlockReason: string?): LobbyPvpButtonState`
   - `visible = (activeFloor == nil or activeFloor <= 0)`.
   - `locked = (carryingCage == true) or (type(entryBlockReason) == "string" and entryBlockReason ~= "")`.
   - `enabled = visible and not locked and (pvpEnabled == true)`.
7. `DiabloHudRules.computeFriendBonus(friendCountInServer: number?): FriendBonusDisplay`
   - `+10%` per friend, capped at `+30%` (`PER_FRIEND_PCT = 10`, `MAX_BONUS_PCT = 30`).
   - Non-finite / `<= 0` -> `visible = false, friendCount = 0, bonusPct = 0, text = ""`.
   - `1 -> "+10%"`, `2 -> "+20%"`, `3+ -> "+30%"`.
8. `DiabloHudRules.shouldShowCenterSkillSlots(inputMode: string): boolean`
   - **Mobile Option B rule**: returns `false` when `inputMode == "Touch"`, and `true` for `"Keyboard"` / `"Gamepad"` / any other value.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/UIThemeTokens.spec.luau` verifies all 5 `ORBS` palettes, `PVP_BADGE` (`Off`/`On`), `BARS.HunterExp`, and fallback behavior.
- [ ] `tests/unit/ResponsiveUiRules.spec.luau` verifies zero overlap and inside-canvas bounds across all 10 device profiles (`667×375`, `844×390`, `915×412`, `1024×768`, `960×540`, `800×600`, `700×700`, `1920×1080`, `2560×1440`, `3840×2160`) for BOTH `"Keyboard"` (full Diablo bar) and `"Touch"` (Option B compact Diablo bar + 6-button `TouchCombatPad` + `200×200` bottom-left thumbstick reserve + mid-right `Beasts` + top-left `Settings` gear).
- [ ] `tests/unit/DiabloHudRules.spec.luau` covers orb ratios (`0`, partial, overflow, `NaN`/`Inf`), all 4 weapon orb normalizations, 10-segment EXP math (0%, partial, max-level), cooldown text formatting (`0`, `0.04 -> "0.1s"`, `2.4 -> "2.4s"`, `12.1 -> "13s"`), `Special` full-gauge readiness, Lobby vs Dungeon PVP visibility/lock states, Friend Bonus (`0/1/2/3/5/-1/NaN`), and Option B `shouldShowCenterSkillSlots`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`).
- [ ] Zero Roblox engine globals inside `Shared/Config/` or `Shared/Rules/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-096.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (no client/server adapters yet).
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 7. Implementation Result
- **Status**: DONE (`Grok 4.7 High`)
- **verify.ps1**: `PASS 615/615 (75 files)`
- Added `ORBS`, `PVP_BADGE`, `BARS.HunterExp`, and the three palette lookups. `DiabloHudRules` covers orb ratios, 10-segment EXP, cooldown text, Special readiness, Lobby PVP, Friend Bonus, and Option B skill-slot visibility.
- `ResponsiveUiRules` now places the Settings gear at `(220, 10, 56, 56)`, Beasts at mid-right `88×88`, the cage slot directly beneath it, dungeon actions at `y = 78`, and the Diablo bar at `760×144` (Keyboard) / `500×132` (Touch). PC stats stay at `x = 24`; Touch stats shift to `x = 236`.
- Client and server adapters were not edited. Live widgets that still read legacy anchor fields move in `TASK-097` / `TASK-098`.
