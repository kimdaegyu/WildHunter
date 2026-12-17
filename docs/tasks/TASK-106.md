# TASK-106: TopBar SafeArea Math Fix, Deferred Set Bonus Toggle & Atomic `AutoEquipBest` Server Action (Same Weapon Type)

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Infra

## 1. Goal (1-2 sentences)
Fix three logic/server defects discovered during live testing of the Equipment UI: (1) prevent `computeFullSafeModalLayout` from overlapping the Roblox TopBar by reserving `topSafeInset` (`modalTop`), (2) defer Armor Set Bonuses so `BH`/`AW` set bonuses are inactive until re-enabled later, and (3) replace client multi-fire Auto Best (blocked by `RequestGate` after 1 item) with an atomic single-request `AutoEquipBest` server action that strictly preserves the player's currently equipped `WeaponType`.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau`
- `src/ReplicatedStorage/Shared/Rules/EquipmentUiRules.luau`
- `src/ReplicatedStorage/Shared/Rules/EquipmentStatsRules.luau`
- `src/ServerScriptService/Server/Domain/EquipmentSessionDomain.luau`
- `src/ServerScriptService/Server/Adapters/EquipmentRuntimeAdapter.luau`
- `tests/unit/ResponsiveUiRules.spec.luau`
- `tests/unit/EquipmentUiRules.spec.luau`
- `tests/unit/EquipmentStatsRules.spec.luau`
- `tests/unit/EquipmentSessionDomain.spec.luau`
- `tests/sim/EquipmentBuilds.spec.luau` *(update any assertion expecting active set bonus multipliers by default, or pass `enableSetBonuses = true` where specifically testing future set math)*

### Out of Scope (Do NOT touch)
- `EquipmentHudController.client.luau`, `UITheme.luau`, `PopButton.luau`, `GradeCard.luau` — handled in `TASK-107` (`Claude Sonnet 5.5` visual overhaul).
- Excel sheets, `WildHunter.csv`, 9-Slice PNGs, or `HudIcons` atlas — already synced by Antigravity.
- Roblox Studio MCP commands.

## 3. Reference (Optional — KDS Reuse)
- SafeArea & deferred set spec: `docs/UI_GUIDELINES.md` (Section 2 `Full-SafeArea Modal`), `docs/GDD.md` (Section 5 Armor row).

## 4. Specification & Data Contracts

### 4.1 `ResponsiveUiRules.luau` — Strict TopBar Clearance (`modalTop`)
- **Root Cause**: `ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets` only excludes device notches/home indicator and does **NOT** exclude Roblox's TopBar (`GuiService:GetGuiInset().Y`, ~58 screen px). Centering a `virtualH - 28` modal placed its top at `y = 14`, colliding directly with `[Roblox][=][Chat][Gear]`.
- **Updated Signature & Return Type**:
  ```luau
  export type FullSafeModalLayout = {
      modalTop: number,       -- NEW: vertical offset below Roblox TopBar in virtual design px
      modalWidth: number,
      modalHeight: number,
      headerHeight: number,
      leftColWidth: number,
      centerColWidth: number,
      rightColWidth: number,
      bagColumns: number,
      bagTileSize: number,
      stagedRowHeight: number,
      stagedTitleSize: number,
      stagedDescSize: number,
      scrollBarThickness: number, -- Always 0
  }

  function ResponsiveUiRules.computeFullSafeModalLayout(
      virtualW: number,
      virtualH: number,
      isTouch: boolean?,
      topInsetDesignPx: number? -- Caller passes (GuiService:GetGuiInset().Y / scale)
  ): FullSafeModalLayout
  ```
- **Exact Math**:
  1. `DEFAULT_TOPBAR_DESIGN_PX = 84` (safely clears Roblox TopBar on 1080p PC, 4K PC, Tablet, and iPhone 17 Pro).
  2. `topSafe = math.max(DEFAULT_TOPBAR_DESIGN_PX, if isFinitePositive(topInsetDesignPx) then math.ceil(topInsetDesignPx :: number) + 12 else 0)`
  3. `bottomMargin = if touch then 20 else 16`, `marginX = 16`, `colGap = 14`, `bodyPad = 14`.
  4. `modalTop = topSafe`
  5. `modalHeight = math.max(700, math.floor(height - topSafe - bottomMargin))`
  6. `modalWidth = math.max(1200, math.floor(width - marginX * 2))`
  7. Invariant: `modalTop >= 84` AND `modalTop + modalHeight <= height - bottomMargin` (0px TopBar collision on every device!).
  8. Recalculate `leftColWidth` (`math.clamp(math.floor(modalHeight * 0.60), 540, 640)`), `centerColWidth` (`math.clamp(math.floor(modalHeight * 0.50), 460, 530)`), and `rightColWidth = math.max(380, innerW - leftColWidth - centerColWidth)` so 1:1 square gear slots fit comfortably inside the new `modalHeight` while the right Inventory Bag absorbs extra horizontal width on 20:9 mobile.

### 4.2 Defer Armor Set Bonuses (`EquipmentStatsRules.luau` & `EquipmentUiRules.luau`)
- Add optional `enableSetBonuses: boolean?` to `EquipmentStatsRules.TotalStatsInput` (**default `false`** — set bonuses deferred in V1!).
  - When `enableSetBonuses ~= true`: `activeSets = {}`, and no `Set2Stat` / `Set4Stat` multipliers or bonuses are added to `damage`, `hp`, `criRate`, `partBreakMult`, `stunMult`, `dodgeCooldownReduceAdd`, or `critDamageAdd`.
  - When `enableSetBonuses == true`: preserves existing 2-set / 4-set math cleanly so set bonuses can be re-enabled in a future update with 1 flag!
- In `EquipmentUiRules.computeInlineDiff`:
  - Return `setChanges = {}` when set bonuses are deferred (or add optional `enableSetBonuses: boolean?` defaulting to `false`).

### 4.3 `EquipmentUiRules.pickBestLoadoutUids` — Preserve Equipped `WeaponType`
- Update signature (backwards-compatible optional 4th argument):
  ```luau
  function EquipmentUiRules.pickBestLoadoutUids(
      weapons: { GearSummaryItem },
      armors: { GearSummaryItem },
      accessories: { GearSummaryItem },
      preferredWeaponType: string? -- e.g., "Greatsword" from currently equipped weapon
  ): {
      weaponUid: string?,
      armorBySlot: { [string]: string },
      accessoryBySlot: { [string]: string },
  }
  ```
- Also allow `weaponType: string?` on `GearSummaryItem`.
- **Weapon Selection Rule**:
  1. If `preferredWeaponType ~= nil` and at least one owned weapon has `item.weaponType == preferredWeaponType`, **filter weapon candidates strictly to `item.weaponType == preferredWeaponType`** before picking the highest-scoring weapon (never switch Greatsword -> Hammer/Staff/DualBlades!).
  2. Only if `preferredWeaponType == nil` (no weapon equipped) or zero owned weapons match `preferredWeaponType`, fall back to picking the best weapon across all owned weapons.
  3. Scoring per slot (Weapon / Armor 8 slots / Accessory 5 slots): `gradeId` desc -> `tier` desc -> primary continuous affix sum (`AttackPower` / `MaxHP`) desc -> `uid` asc tie-break.

### 4.4 Atomic Server Action `AutoEquipBest` (`EquipmentSessionDomain.luau` + `EquipmentRuntimeAdapter.luau`)
- **Root Cause**: Client previously fired up to 14 separate `EquipmentAction` remotes in one frame, causing `RequestGate` to drop 13 of them so only 1 item equipped.
- **Pure Domain Function (`EquipmentSessionDomain.luau`)**:
  ```luau
  function EquipmentSessionDomain.autoEquipBest(
      profile: DataConfig.PlayerProfile,
      catalog: EquipmentTableLoader.LoadedEquipmentData,
      statOptions: StatOptions?
  ): (boolean, DataConfig.PlayerProfile | string, EquipmentSnapshot?)
  ```
  - Rules:
    1. Determine `preferredWeaponType`: look up `profile.equippedWeaponUid` in `profile.weapons`; if found, `preferredWeaponType = equippedWeapon.weaponType` (else `nil`).
    2. Build summary lists for `profile.weapons`, `profile.armors`, `profile.accessories` and call `EquipmentUiRules.pickBestLoadoutUids(weapons, armors, accessories, preferredWeaponType)`.
    3. Clone `profile` and atomically apply ALL selected slots in one pass:
       - `nextProfile.equippedWeaponUid = best.weaponUid` (if non-nil)
       - For every armor slot with a best `uid`: `nextProfile.equippedArmor[slot] = uid`
       - For every accessory slot (`Necklace`, `Earring`, `RingL`, `RingR`, `Charm`) with a best `uid`: `nextProfile.equippedAccessories[slot] = uid`
    4. Validate resulting loadout via `EquipmentStatsRules`, compute updated `EquipmentSnapshot`, and return `(true, nextProfile, snapshot)`. (If already optimal / nothing changed, still return `(true, nextProfile, snapshot)` cleanly without error.)
- **Server Adapter (`EquipmentRuntimeAdapter.luau`)**:
  - Handle action `"AutoEquipBest"` inside the `EquipmentAction` remote handler:
    - Runs under a single `RequestGate` check.
    - Calls `EquipmentSessionDomain.autoEquipBest`, saves the updated profile, refreshes the player's equipped 3D weapon model + humanoid MaxHP/WalkSpeed/combat stats, and fires a single `EquipmentStateSync` (`lastAction = "AutoEquipBest"`, `ok = true`) back to the client!

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `ResponsiveUiRules.computeFullSafeModalLayout` guarantees `modalTop >= 84` and `modalTop + modalHeight <= virtualH - bottomMargin` across Phone (`844×390`, `874×402`), Tablet (`1024×768`), Windowed (`960×540`), and Desktop (`1920×1080`, `3840×2160`).
- [x] `EquipmentStatsRules.computeTotalStats` returns `activeSets = {}` and applies zero set bonuses by default (`enableSetBonuses` omitted/`false`), while still computing set bonuses when `enableSetBonuses = true`.
- [x] `EquipmentUiRules.pickBestLoadoutUids` keeps `Greatsword` when `preferredWeaponType = "Greatsword"` even if a higher-grade `Hammer` exists in inventory.
- [x] `EquipmentSessionDomain.autoEquipBest` equips optimal weapon (same `WeaponType`) + all 8 armor slots + all 5 accessory slots in a single call, returning updated `snapshot`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + all `lune` tests).

## 7. Implementation Result
- `computeFullSafeModalLayout` now returns `modalTop` (default 84, or `ceil(topInset)+12` when that is larger) and keeps `modalTop + modalHeight` inside the bottom margin.
- Set bonuses stay off unless `enableSetBonuses == true`. `computeInlineDiff` returns `setChanges = {}` in that default.
- `pickBestLoadoutUids` keeps the equipped `WeaponType` when any owned weapon matches it.
- `EquipmentSessionDomain.autoEquipBest` equips that weapon plus 8 armor and 5 accessory slots in one profile clone. `EquipmentRuntimeAdapter` handles `"AutoEquipBest"` under one `RequestGate` check, saves, refreshes MaxHP / WalkSpeed / the equipped weapon model, and fires one `EquipmentStateSync`.
- `verify.ps1`: `PASS 635/635 (75 files)`.
- Gate-only assertion updates outside the feature list: HudIcons slots now run `9001..9050`, and `itemsById` count is `55`, matching sheets already synced before this ticket. `Zone1EconomyBalance` counts equipped bone pieces instead of `activeSets`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-106.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify client UI files (`EquipmentHudController.client.luau`, `UITheme.luau`, etc.) or Excel sheets.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
