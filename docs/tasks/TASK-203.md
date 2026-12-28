# TASK-203: HUD Revamp — BigNum EXP, Left-Rail BM Buttons, Hide Craft, Locked Slots & 7-Hub Skill Tree UI

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (1073/1073 tests passing)
- **Pillar**: Idle | HackAndSlash

## 1. Goal (1-2 sentences)
Update WildHunter's responsive HUD and modals (`1920×1080` `ResponsiveCanvas`) to display BigNum Hunter EXP at Bottom-Left, expose the single-button Step-Up EXP Pass & 30-Day Monthly Boost on the Left-Middle Rail (hiding legacy `Craft`), render locked B1..B12 equipment slots + `Lv.XX` item badges + floor-unlock dungeon gating, and expand the Skill Tree board to 7 Hubs (`Lv.1..75`, 18 nodes).

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau` (update Left-Rail rect bounds if needed & verify anti-overlap across all devices)
- `src/ReplicatedStorage/Shared/Rules/EquipmentUiRules.luau` (locked slot state, `Lv.XX` item label formatting, `DummyExpRate` label)
- `src/ReplicatedStorage/Shared/Rules/SkillTreeUiRules.luau` (7-hub layout / horizontal scroll metrics for `Lv.1/5/10/15/35/50/75`)
- `src/StarterPlayer/StarterPlayerScripts/Client/LobbyHudController.client.luau` (or matching HUD controller handling Bottom-Left currency & Left-Middle Rail)
- `src/StarterPlayer/StarterPlayerScripts/Client/EquipmentModalController.client.luau` (locked slot badges `B2F..B12F`, `Lv.XX` tooltip/card tag, `Equip Best` / better-gear quick-equip toast)
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonSelectorController.client.luau` (`권장 Lv.XX` advisory, `floor > highestClearedFloor + 1` lock state, `EquipInventoryOverflow` warning)
- `src/StarterPlayer/StarterPlayerScripts/Client/SkillTreeModalController.client.luau` (7-hub 18-node rendering with `ScrollBarThickness = 0`)
- `tests/unit/ResponsiveUiRules.spec.luau`, `tests/unit/EquipmentUiRules.spec.luau`, `tests/unit/SkillTreeUiRules.spec.luau`

### Out of Scope (Do NOT touch)
- Do NOT implement fullscreen Level-Up VFX/SFX/Milestone Popup in this ticket (handled in `TASK-204`).
- Do NOT edit server `MarketplaceService` or `DataConfig` (`TASK-201` / `TASK-202`).
- Do NOT place any non-combat button inside Bottom-Right Mobile Touch Zone (`Y >= 0.66`, `X >= 0.72`).

## 3. Reference
- `docs/UI_GUIDELINES.md` (Style 1 Deep Slate Action Pop, `UIThemeTokens`, `ResponsiveCanvas.fitText`, `Y < 0.66` Left-Rail safe rule, `ScrollBarThickness = 0`)
- Skill: `.agents/skills/responsive-roblox-ui/SKILL.md`

## 4. Specification & Data Contracts
1. **Bottom-Left Stat Stack (BigNum Hunter EXP)**:
   - Remove the legacy `Weapon Mastery` row.
   - Render `Hunter EXP` row with EXP icon + `BigNumberRules.format(hunterExp)` (and live `+{format(expRate)}/s` highlight while auto-training on the Training Dummy).
2. **Left-Middle Rail (`Y < 0.66` Strict Mobile Safe Zone)**:
   - Temporarily hide the legacy `Craft` menu button (keep `Equipment` and `Skills`).
   - Add **1 compact Step-Up EXP Boost button**:
     - Reads `ExpPassTier` (`0..5`) and `MonetizationRules.getNextStepUpTier(tier)`.
     - Displays ONLY the next unowned tier: e.g. `2x EXP` + `3 R$` → `4x EXP` + `19 R$` → `8x EXP` + `79 R$` → `16x EXP` + `249 R$` → `32x EXP` + `599 R$`.
     - Hides automatically once `tier >= 5`.
   - Add **1 compact 30-Day Monthly Boost button**:
     - When inactive: `2x EXP · 2x DROP` + `299 R$` (`30D`).
     - When active: Emerald/Gold badge showing `D-{remainingDays}` (clicking prompts `+30D` stack extension).
   - Clicking either BM button fires the `MonetizationAdapter` purchase prompt RemoteEvent.
3. **Equipment Modal & Quick-Equip UX**:
   - Render all 14 slots; slots where `not EquipmentSlotUnlockRules.isSlotUnlocked(slot, highestClearedFloor, floorConfigs)` display a crisp padlock overlay + floor hint (`B2F`, `B9F`, etc.) and disable equip interaction.
   - Display `Lv.{itemLevel}` badge on every gear card and inspector header.
   - Add a non-intrusive **Better Gear Quick-Equip toast** (or `Equip Best` button) so fast early Lv.1..30 gear upgrades require 1 click instead of manual inventory digging.
4. **Dungeon Selector Modal**:
   - Display `권장 Lv.{recommendedHunterLv}` and `최대 장비 Lv.{floorMaxItemLv}` + unlocked slot icon/badge per floor (`B1..B12`).
   - Disable `Create` and `Join` ONLY when `floor > highestClearedFloor + 1` (previous floor boss not yet cleared) or when `EquipInventoryOverflow == true` (showing a clear `"인벤토리를 정리해주세요 (>200)"` localized hint).
5. **7-Hub Skill Tree UI**:
   - Support all 7 hubs (`Lv.1 / 5 / 10 / 15 / 35 / 50 / 75`, 18 nodes) cleanly inside the Full-SafeArea modal (`ScrollingFrame` with `ScrollBarThickness = 0` or responsive 7-column spacing) with zero text clipping across EN + KO via `ResponsiveCanvas.fitText`.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `ResponsiveUiRules` anti-overlap unit tests pass across Mobile (`667×375`, `844×390`, `915×412`), Tablet (`1024×768`), Windowed PC (`800×600`, `700×700`), and Desktop (`1920×1080`, `2560×1440`, `3840×2160`) with the new Left-Rail BM buttons active.
- [x] `EquipmentUiRules` and `SkillTreeUiRules` unit tests cover locked slots (`B1..B12`), `Lv.XX` labels, `DummyExpRate`, and 7-hub 18-node layout bounds.
- [x] All player-facing strings use `Localization` / `LocalizationKeys` (`AutoLocalize = false`, zero hardcoded copy).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-203.md and docs/UI_GUIDELINES.md and implement strictly within Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter UiRules -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-203.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
