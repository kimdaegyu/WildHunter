# TASK-241: Floating Square Icon HUD Rail, Borderless BM Stickers & Boss HP Bar v2

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (1143/1143 tests, verify.ps1 exit 0)
- **Pillar**: BossAction
- **Depends On**: `TASK-238` (uses `TASK-240` overlays/icons automatically once uploaded, with clean native fallback if `assetId == 0`)

## 1. Goal (1-2 sentences)
Replace the flat horizontal left-rail menu bars with `SampleUI`-inspired floating square 3D icon cards (overflowing icon + bottom-edge overlapping bold label + outer notification dot), convert Step-Up EXP and Monthly Boost into compact borderless illustrated sticker promos with slow rotating radial aura, and upgrade the Dungeon Boss HP Bar (`ProgressBar` + `DungeonHudController`) with a delayed damage-trail bar, diagonal gloss stripe, left-protruding boss portrait medallion, and enraged crimson pulse.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau` (update `EQUIPMENT_HUD` rail dimensions for compact 2-column or vertical square icon grid while strictly preserving `Y < 0.66` mobile anti-overlap!)
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/Components/ProgressBar.luau` (add optional `damageTrail: boolean?` ghost drain fill + optional tiled gloss stripe overlay)
- `src/StarterPlayer/StarterPlayerScripts/Client/EquipmentHudController.client.luau` (convert `GearMenu` & `SkillMenu` to `88×88` floating square icon cards; convert `StepUpExpMenu` & `MonthlyBoostMenu` to borderless sticker promos with rotating aura & Robux pill)
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau` (upgrade `BossHud` slim bar with damage-trail `ProgressBar`, protruding circular `MonsterIconUtil` boss portrait medallion on left edge, enraged crimson rim pulse)
- `tests/unit/ResponsiveUiRules.spec.luau` (verify updated `EQUIPMENT_HUD` rect stays strictly non-overlapping with mobile thumbstick `Y < 0.66`, topbar, and bottom-left stats across all tested viewports)

### Out of Scope (Do NOT touch)
- Right-side `Beasts` button position/behavior in `PenRosterController.client.luau` (already an `88×88` square icon card)
- `DiabloHudBar.luau` bottom-center dual-orb layout or Mobile `TouchCombatPad`
- Equipment/Skills modal internals (handled in `TASK-242`)
- `MonetizationAdapter.luau` / `MonetizationRules.luau` server purchase logic

## 3. Reference (Optional — KDS Reuse)
- None.

## 4. Specification & Data Contracts

### 4.1 Floating Square Icon Cards (`Equipment`, `Skills`) & Borderless BM Stickers
1. **Left-Middle Rail Geometry (`ResponsiveUiRules.EQUIPMENT_HUD`)**:
   - Keep `edgeMargin = 24`, `leftRailAnchorY = 0.40`.
   - Use a compact 2-row × 2-column (or clean stacked) layout within `leftRailWidth = 204`, `leftRailHeight = 208` so the bottom edge stays well above `Y = 0.66` on every aspect ratio (`667×375`, `844×390`, `1024×768`, `960×540`, `700×700`, `1920×1080`, `3840×2160`):
     - Row 1 (Primary menus): `[Equipment 88×88]` + `[Skills 88×88]` (gap `12px`, `ClipsDescendants = false`).
     - Row 2 (BM Stickers, only visible when unowned/active): `[Step-Up EXP 88×92]` + `[Monthly Boost 88×92]` (borderless transparent container, `ClipsDescendants = false`).
2. **Square Icon Card Anatomy (`Equipment`, `Skills`)**:
   - `88×88` glossy 9-Slice face (`BtnPrimary` emerald for Equipment, `BtnReward` gold for Skills) with `ClipsDescendants = false`.
   - **Protruding Icon**: `76×76` `ImageLabel` (`HudIconUtil.Ids.Equipment` / `Skills`) centered slightly upward (`Position = UDim2.fromScale(0.5, 0.42)`) so the top of the 3D icon breaks cleanly across the upper rim.
   - **Bottom Overlapping Label**: Bold `FredokaOne` (`UITheme.resolveFont("display")`) localized caption anchored at `Position = UDim2.fromScale(0.5, 0.94)`, `Size = UDim2.fromOffset(104, 26)` with crisp `3px` dark `UIStroke` (`StrokeDark`) + `ResponsiveCanvas.fitText(label, 20, 8)`.
   - **Outer Notification Badge**: Skills SP badge (`skillPointBadge`) pops cleanly outside top-right (`Position = UDim2.fromScale(0.98, 0.02)`, `AnchorPoint = Vector2.new(0.7, 0.3)`).
   - Hover/press uses `UiMotion.tweenScale` (`1.06×` hover / `0.92×` press) + `UiMotion.tryPlayHoverSfx()` + `SoundManager.playCue("UiClick")`.
3. **Borderless BM Stickers (`StepUpExpMenu`, `MonthlyBoostMenu`)**:
   - Transparent root button (`BackgroundTransparency = 1`, zero dark rectangular box!).
   - Behind the icon: rotating `RadialAura` image (`UiSkinAssets.get("RadialAura")`, tinted `#38BDF8` for Step-Up / `#FDE047` for Monthly, rotating `25 deg/sec` via single `RunService.Heartbeat` paused when `ReducedVfx == true` or `FullSafeModalOpen == true`; falls back cleanly to a soft glowing circle if `RadialAura` assetId is `0`).
   - Center: oversized glowing icon (`62×62`) + compact curved/bold gradient top tag (`2x EXP`, `VIP 30D` from existing `LocalizationKeys`) + bright lime/gold bottom price pill (`3 R$`, `299 R$` / `D-XX`).
   - Preserves existing `MonetizationAction` (`PromptStepUpPass`, `PromptMonthlyBoost`), visibility rules (hide Step-Up when all 5 tiers owned), and `FullSafeModalOpen` hide behavior.

### 4.2 `ProgressBar.luau` Damage Trail & Gloss Stripe
Extend `ProgressBarOptions` backward-compatibly:
```luau
export type ProgressBarOptions = {
	-- existing fields unchanged
	damageTrail: boolean?, -- when true, dropping ratio leaves a delayed pale-gold ghost bar draining over 0.45s
	stripeOverlay: boolean?, -- when true, overlays tiled HeaderStripe (if uploaded) at Transparency 0.85
}
```
- When `damageTrail == true`:
  - Add a `Trail` frame (`BackgroundColor3 = Color3.fromRGB(254, 240, 138)`, `ZIndex = 1`, behind `Fill` at `ZIndex = 2`).
  - When `newRatio < currentRatio`, keep `Trail` at previous width and tween `Trail.Size` to `goal` after a `0.18s` delay (`0.42s`, `Quad`, `Out`). When `newRatio >= currentRatio` or `instant == true`, snap `Trail.Size = goal` immediately.
  - Cancel all trail tasks/tweens cleanly in `destroy()`.

### 4.3 Dungeon Boss HP Bar v2 (`DungeonHudController.client.luau`)
- Keep `BossHud` positioned inside `ResponsiveUiRules.DUNGEON_HUD` bounds (never overlapping TopBar or `BossMeta` timer/revive pills).
- Enable `damageTrail = true` and `stripeOverlay = true` on `hpBar`.
- Add a **Left-Protruding Boss Portrait Medallion** (`58×58` circular badge anchored at `(-14, 0.5)` on `bossPanel` with `ClipsDescendants = false`, dark slate interior, `3px` crimson/gold border, displaying `MonsterIconUtil.apply(portrait, boss.monsterId)` with safe fallback if missing). Shift `bossName` left padding to `54px` so it never touches the medallion.
- When `boss.isEnraged == true`, gently pulse the boss frame outer stroke between `#EF4444` and `#FCA5A5` (disabled when `ReducedVfx == true`).
- Apply `UITheme.resolveFont("display")` + `UITheme.applyGradientText(bossName, "Primary", 3)` and `UITheme.applyGradientText(hpLabel, "Gold", 2.5)`.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/ResponsiveUiRules.spec.luau` passes all anti-overlap checks across Mobile (`667×375`, `844×390`, `915×412`), Tablet (`1024×768`), Windowed (`960×540`, `800×600`, `700×700`), and Desktop (`1920×1080`, `2560×1440`, `3840×2160`).
- [ ] Zero leaked `Heartbeat` connections or trail tweens on cleanup/destroy.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-241.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter ResponsiveUi -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-241.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
