# TASK-074: Combat TempShield HUD Bar & Diablo Gear Drop / Full-Bag Loot Feedback

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: BossAction / HackAndSlash

## 1. Goal (1-2 sentences)
Complete the client-side combat and loot feedback loop for the 14-slot hybrid equipment milestone (`TASK-071..072`): display the server-replicated `TempShield` overheal barrier above the bottom combat hotbar in `CombatController`, and surface all dropped Weapons/Armor/Accessories (`droppedGear`) plus `equipInventoryFull` warnings in `FieldMobController` 3D loot callouts and `DungeonHudController` reward/toast banners.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/EquipmentUiRules.luau` *(add pure helpers `computeShieldHudState`, `extractGearDropEntries`, and `shouldHighlightFieldLoot`)*
- `tests/unit/EquipmentUiRules.spec.luau` *(add unit test coverage for shield HUD state, gear drop extraction/dedup/sorting, and field-loot highlight triggers)*
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau` *(render a compact `TempShield` bar directly above `BottomHotbar` bound to `player:GetAttribute("TempShield")` and `Humanoid.MaxHealth`, hidden when `<= 0`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau` *(upgrade `onLoot` to show all `body.droppedGear` Weapons/Armor/Accessories colored by 5-grade without duplicating legacy `body.accessory`, plus a crimson `Loot.BagFull` floating line when `body.equipInventoryFull == true`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau` *(upgrade `buildBossRewardSummary` to list all `payload.droppedGear` drops + `Loot.BagFull` without duplicating `payload.accessory`, and show a brief non-blocking loot toast on field mob drops when Epic+ gear drops or `equipInventoryFull == true`)*
- `src/localization/WildHunter.csv` *(add new EN + KO strings and run `scripts/sync-content.ps1`)*

### Out of Scope (Do NOT touch)
- Any Server Adapter, Server Domain, `DataConfig.luau`, or Excel `.xlsx` table (`TempShield`, `droppedGear`, and `equipInventoryFull` are already replicated by `TASK-071` and `TASK-072`).
- `EquipmentHudController.client.luau` (`TASK-073`).
- Bottom-right Mobile Touch Pad layout (`Y >= 0.66`, `X >= 0.72` reserved per `docs/UI_GUIDELINES.md`).

## 3. Reference (Optional — KDS Reuse)
- Follow `docs/UI_GUIDELINES.md` and skill `responsive-roblox-ui`: mount inside existing `ResponsiveCanvas` roots, minimum design font `>= 20`, `AutoLocalize = false`, zero hardcoded player-facing strings.
- Server payload shapes (already live in `DungeonRuntimeAdapter.luau` & `CombatRuntimeAdapter.luau`):
  - `Player:GetAttribute("TempShield")`: `number` (`0` when inactive/expired; capped at `MaxHealth * 0.25` by server).
  - `FieldLootNotify` payload:
    - `droppedGear`: `{ { category: "Weapon" | "Armor" | "Accessory", templateId: number, nameKey: string?, gradeId: number, uid: string } }?`
    - `accessory`: `{ templateId: number, gradeId: number }?` *(legacy fallback on boss kill; already included inside `droppedGear` when `droppedGear` is non-empty)*
    - `equipInventoryFull`: `boolean?`
    - `isBossKill`: `boolean?`

## 4. Specification & Data Contracts

### 4.1 Pure Helpers (`src/ReplicatedStorage/Shared/Rules/EquipmentUiRules.luau`)
100% pure Luau (`--!strict`, zero Roblox engine globals):
```luau
export type ShieldHudState = {
	visible: boolean,
	amount: number,
	displayText: string, -- BigNumberRules.format(math.floor(amount + 0.5)) when visible, else "0"
	fillRatio: number,   -- clamped [0, 1] against maxHp * (maxShieldRatio or 0.25)
}

export type GearDropDisplayEntry = {
	category: "Weapon" | "Armor" | "Accessory",
	templateId: number,
	gradeId: number,
	nameKey: string?,
}

function EquipmentUiRules.computeShieldHudState(
	tempShield: unknown,
	maxHp: unknown,
	maxShieldRatio: number?
): ShieldHudState

function EquipmentUiRules.extractGearDropEntries(
	droppedGear: unknown,
	legacyAccessory: unknown
): { GearDropDisplayEntry }

function EquipmentUiRules.shouldHighlightFieldLoot(
	entries: { GearDropDisplayEntry },
	equipInventoryFull: unknown,
	minHighlightGrade: number?
): (boolean, number)
```
Rules & edge cases:
1. **`computeShieldHudState`**:
   - Non-number, `NaN`, `Inf`, or `<= 0` `tempShield` -> `{ visible = false, amount = 0, displayText = "0", fillRatio = 0 }`.
   - `ratioCap = if finite positive maxShieldRatio then maxShieldRatio else 0.25`.
   - `safeMaxHp = if finite positive maxHp then maxHp else 100`.
   - `shieldCap = math.max(1, safeMaxHp * ratioCap)`.
   - `rounded = math.max(1, math.floor(amount + 0.5))`.
   - `fillRatio = math.clamp(amount / shieldCap, 0, 1)`.
   - `displayText = BigNumberRules.format(rounded)`.
2. **`extractGearDropEntries`**:
   - Never mutates caller tables.
   - If `droppedGear` is a table containing at least one valid entry (`category` is `"Weapon" | "Armor" | "Accessory"`, positive integer `templateId`, finite `gradeId` clamped/floored to `1..5`, optional non-empty string `nameKey`), collect all valid entries, sort descending by `gradeId` (preserving input order for ties), and **ignore `legacyAccessory`** (prevents duplicate accessory display on boss kills!).
   - Only when `droppedGear` is nil or produces 0 valid entries, inspect `legacyAccessory`: if it is a table with positive integer `templateId` and finite `gradeId`, return `{ { category = "Accessory", templateId = templateId, gradeId = clampedGrade, nameKey = optionalNameKey } }`.
   - Invalid/malformed elements inside `droppedGear` are safely skipped.
3. **`shouldHighlightFieldLoot`**:
   - Scans `entries` for `highestGrade` (0 if empty).
   - `threshold = if finite integer minHighlightGrade then math.clamp(minHighlightGrade, 1, 5) else 3` (`3 = Epic+`).
   - Returns `(equipInventoryFull == true or highestGrade >= threshold, highestGrade)`.

### 4.2 Client UI Wiring
1. **`CombatController.client.luau` (`TempShield` Bar)**:
   - Create a compact `ShieldPanel` (`320 × 30` design px, `AnchorPoint(0.5, 1)`, positioned centered above `BottomHotbar` at `UDim2.new(0.5, 0, 1, -(C.HUD.bottomMargin + C.HUD.hotbarHeight + 8))`) inside `root` (`WildHunterCombatHud` `ResponsiveCanvas`), `Visible = false` initially.
   - Inside `ShieldPanel`: a `ProgressBar` (or styled cyan fill bar `#38BDF8`) + localized label (`Combat.Shield.Label`, e.g. `Shield +{amount}` / `보호막 +{amount}`, font size `20`, `AutoLocalize = false` via `ResponsiveCanvas.fitText`).
   - Update via `EquipmentUiRules.computeShieldHudState(player:GetAttribute("TempShield"), humanoidMaxHp, 0.25)`:
     - Connect `player:GetAttributeChangedSignal("TempShield")` and refresh on `CharacterAdded` / `Humanoid.MaxHealth` change / locale change (`Localization.onChanged`), and clean up all connections/handles in `cleanup()`.
     - Never alter `BottomHotbar` dimensions (`hotbarWidth`/`hotbarHeight`) or encroach on Bottom-Right touch controls.
2. **`FieldMobController.client.luau` (`FieldLootNotify` 3D Floating Callouts)**:
   - Build lookup maps for `WeaponDataSheet` (`weaponNames[id] = NameKey`) and `ArmorPartDataSheet` (`armorNames[id] = NameKey`) alongside existing `accessoryNames` / `gradeNames`.
   - In `onLoot(payload)`:
     - Replace the legacy single `body.accessory` block with `EquipmentUiRules.extractGearDropEntries(body.droppedGear, body.accessory)`.
     - For each entry (already sorted highest grade first): resolve item name via `entry.nameKey` (preferred, localized) or fallback map (`weaponNames` / `armorNames` / `accessoryNames`), resolve `gradeText` via `gradeNames[entry.gradeId]`, color with `UITheme.color(UIThemeTokens.getGradeStyle(entry.gradeId).textHex)`, and append a floating loot line formatted with `LocalizationKeys.Loot_GearDrop` (`[{grade}] {name}`).
     - If `body.equipInventoryFull == true`, append a crimson floating warning line using `LocalizationKeys.Loot_BagFull`.
     - Respect existing `ReducedVfx` line cap while keeping gear drops and bag-full warning near the top of `lines` so they are never silently clipped before gold/exp!
3. **`DungeonHudController.client.luau` (Boss Reward Summary & Field Epic+ / Bag-Full Toast)**:
   - Build `weaponNameKeys` and `armorNameKeys` from `WeaponDataSheet` / `ArmorPartDataSheet` alongside existing `accessoryNameKeys` / `gradeNameKeys`.
   - In `buildBossRewardSummary(payload)`:
     - Replace the single `payload.accessory` block with `EquipmentUiRules.extractGearDropEntries(payload.droppedGear, payload.accessory)` so all dropped Weapons, Armor, and Accessories appear with `[Grade] Name` (`LocalizationKeys.Loot_GearDrop`) without duplicating the first accessory.
     - If `payload.equipInventoryFull == true`, append `LocalizationKeys.Loot_BagFull`.
   - In the `FieldLootNotify` listener (`lootInstance.OnClientEvent`):
     - Existing boss kills (`body.isBossKill == true`) keep calling `showBossRewardToast(body)` (using `Boss_Reward_Title`).
     - For non-boss field kills (`body.isBossKill ~= true`): call `EquipmentUiRules.shouldHighlightFieldLoot(entries, body.equipInventoryFull, 3)`. If `true` and an active boss reward toast is NOT currently visible, show the toast banner briefly (`2.5s`) using `LocalizationKeys.Loot_FieldDropTitle` (or `LocalizationKeys.Loot_BagFull` when only bag-full triggered) and the formatted gear drop / bag-full summary (re-rendered cleanly on locale change).
4. **Localization (`src/localization/WildHunter.csv`)**:
   - Add EN (`Source`) + KO (`ko`) rows:
     - `Combat.Shield.Label`: `Shield +{amount}` / `보호막 +{amount}`
     - `Loot.GearDrop`: `[{grade}] {name}` / `[{grade}] {name}`
     - `Loot.BagFull`: `Equipment Bag Full!` / `장비 가방 가득 참!`
     - `Loot.FieldDropTitle`: `Rare Gear Obtained` / `희귀 장비 획득`
   - Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1`.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/EquipmentUiRules.spec.luau` verifies:
  1. `computeShieldHudState`: zero/negative/NaN/Inf hidden, positive shield visible with accurate `fillRatio` clamped `[0, 1]` against `MaxHP * 0.25`, and `BigNumberRules` formatting.
  2. `extractGearDropEntries`: parses multi-category `droppedGear` sorted descending by `gradeId` (stable ties), ignores `legacyAccessory` when `droppedGear` is non-empty, falls back to `legacyAccessory` when `droppedGear` is nil/empty, skips malformed rows, and does not mutate inputs.
  3. `shouldHighlightFieldLoot`: triggers on `equipInventoryFull == true` or `gradeId >= 3`, stays false for Common/Rare drops with non-full bag.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` and `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` both exit 0 (including localization audit).
- [x] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-074.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (no Server Adapters, Server Domain, DataConfig, or EquipmentHudController edits).
Keep the TempShield bar cleanly above BottomHotbar inside ResponsiveCanvas without altering BottomHotbar dimensions or encroaching on the bottom-right mobile touch pad, and avoid duplicating legacy `accessory` when `droppedGear` is non-empty.
After updating src/localization/WildHunter.csv, run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1`.
Then run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, update TASK-074.md (Status -> DONE + Completion Note) and Section 6 of docs/CURSOR_SOLO_PROTOCOL.md, and report changed files and test summary concisely.
```

## 7. Completion Note
- **Date**: `2026-12-15`
- **Model**: `Grok 4.7 High`
- **verify.ps1**: `PASS 551/551 (72 files)` (`548 -> 551`; `EquipmentUiRules.spec.luau` 7 cases). `sync-content.ps1` exit 0. Localization `357 -> 361 keys`.
- Added pure `computeShieldHudState`, `extractGearDropEntries`, and `shouldHighlightFieldLoot`. A non-empty `droppedGear` ignores legacy `accessory`, so boss loot does not draw the same accessory twice.
- `CombatController` draws a 320×30 `ShieldPanel` centered above `BottomHotbar` inside `WildHunterCombatHud`. `BottomHotbar` size is unchanged, and the bar stays out of the bottom-right touch pad. It follows `TempShield`, `Humanoid.MaxHealth`, and locale, and hides at `<= 0`.
- Field floating loot and the boss reward summary list every valid Weapon/Armor/Accessory drop, highest grade first, plus `Loot.BagFull`. Non-boss Epic+ drops or a full bag open a 2.5s toast unless a boss reward toast is already visible.
