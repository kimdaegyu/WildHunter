# TASK-103: Full-SafeArea Equipment UI Layout Math & Inline Diff Comparison Rules

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Infra

## 1. Goal (1-2 sentences)
Add pure-Luau UI formatting and layout rules to support the new Full-SafeArea 3-column Equipment UI: Option A (Center Inline Diff comparison with `RingL`/`RingR` target selection, staged-skill and set-bonus delta previews, `Auto Best` selector) and aspect-locked responsive 3-column geometry (1:1 square gear slots + fluid right-side Inventory Bag column expansion across Mobile 20:9, PC 16:9, and Tablet 4:3).

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/EquipmentUiRules.luau`
- `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau`
- `tests/unit/EquipmentUiRules.spec.luau`
- `tests/unit/ResponsiveUiRules.spec.luau`

### Out of Scope (Do NOT touch)
- `src/StarterPlayer/StarterPlayerScripts/Client/*` — client adapter wiring happens in `TASK-104`.
- `EquipmentAffixRules.luau` / drop rules — handled in `TASK-102` (assume `TASK-102` is merged first; `STAGED_ORDER` includes `MythicDropDouble`).
- Roblox Studio MCP commands.

## 3. Reference (Optional — KDS Reuse)
- Visual & responsive standard: `docs/UI_GUIDELINES.md` (Section 2 `Full-SafeArea Modal` & Section 3 typography).

## 4. Specification & Data Contracts

### 4.1 `EquipmentUiRules.luau` Additions
1. **Update `STAGED_ORDER` & `CANONICAL_ORDER`**:
   - Append `"MythicDropDouble"` to `STAGED_ORDER` (8 staged stats total) and `CANONICAL_ORDER` (`MythicDropDouble = 12`).
2. **Comparison Target Resolution (including `RingL` / `RingR` rule)**:
   ```luau
   export type RingSlotChoice = "RingL" | "RingR"

   export type GearSummaryItem = {
       uid: string,
       category: GearCategory,
       templateId: number,
       slot: string,
       gradeId: number,
       tier: number?,
       setId: number?,
       affixes: { EquipmentAffixRules.AffixEntry },
   }

   function EquipmentUiRules.resolveCompareTargetSlot(
       candidate: GearSummaryItem,
       equippedBySlot: { [string]: GearSummaryItem? },
       preferredRingSlot: RingSlotChoice?
   ): string
   ```
   - Rules:
     - If `candidate.category == "Weapon"`, return `"Weapon"`.
     - If `candidate.slot ~= "Ring"`, return `candidate.slot`.
     - If `candidate.slot == "Ring"`:
       1. If `preferredRingSlot == "RingL"` or `preferredRingSlot == "RingR"`, return `preferredRingSlot`.
       2. Otherwise, if `equippedBySlot.RingL == nil`, return `"RingL"`; else if `equippedBySlot.RingR == nil`, return `"RingR"`.
       3. Otherwise pick whichever equipped ring has lower `gradeId` (tie-break: lower sum of `AttackPower` affix, final tie-break: `"RingR"`).
3. **Inline Diff Comparison (Option A — Center Inspector)**:
   ```luau
   export type DiffDirection = "Up" | "Down" | "Same"

   export type InlineAffixDiffRow = {
       statKey: string,
       candidateValue: number,
       equippedValue: number,
       delta: number,
       direction: DiffDirection,
       isFixed: boolean,
       isStaged: boolean,
       isPercent: boolean,
       -- Optional staged milestone transition when equipping candidate
       stageBeforeLv: number?,
       stageAfterLv: number?,
       stageMaxLv: number?,
       stageAfterExcess: number?,
   }

   export type SetDeltaPreview = {
       setId: number,
       beforeCount: number,
       afterCount: number,
       tierChange: "Gain4" | "Lose4" | "Gain2" | "Lose2" | "None",
   }

   export type InlineCompareResult = {
       targetSlot: string,
       compareEquippedUid: string?,
       isSameItem: boolean,
       rows: { InlineAffixDiffRow },
       setChanges: { SetDeltaPreview },
   }

   function EquipmentUiRules.computeInlineDiff(
       candidate: GearSummaryItem,
       equippedBySlot: { [string]: GearSummaryItem? },
       currentStages: EquipmentStatsRules.StageMap?,
       currentActiveSets: { [number]: number }?,
       preferredRingSlot: RingSlotChoice?
   ): InlineCompareResult
   ```
   - Rules:
     - Computes union of all `statKey`s present on `candidate` (and any lost stats from `equipped` shown as `candidateValue = 0`, `delta = -equippedValue`, `direction = "Down"`).
     - Sort rows in canonical order: `Fixed` first, then `RandomContinuous`, then `Staged` (using `CANONICAL_ORDER`).
     - For staged stats, compute `afterPoints = math.max(0, currentTotalPoints - equippedPts + candidatePts)` and clamp `stageAfterLv = math.min(afterPoints, maxLv)`, `stageAfterExcess = math.max(0, afterPoints - maxLv)`.
     - For `Armor` items with `setId`, compute `SetDeltaPreview` for affected `setId`s (both candidate's `setId` and replaced item's `setId` if different) and classify `Gain4` / `Lose4` / `Gain2` / `Lose2` / `None`.
4. **Auto-Best Selector (Pure Scoring)**:
   ```luau
   function EquipmentUiRules.pickBestLoadoutUids(
       weapons: { GearSummaryItem },
       armors: { GearSummaryItem },
       accessories: { GearSummaryItem }
   ): {
       weaponUid: string?,
       armorBySlot: { [string]: string },
       accessoryBySlot: { [string]: string },
   }
   ```
   - Pure deterministic scoring per slot: highest `gradeId` -> highest `tier` -> highest sum of primary continuous affix (`AttackPower` or `MaxHP`) -> lowest `uid` string tie-break.
   - For `"Ring"`, picks top 2 distinct `uid`s for `RingL` and `RingR`. For `"Charm"`, picks highest-scoring owned Charm (if any).

### 4.2 `ResponsiveUiRules.luau` — Full-SafeArea 3-Column Modal Geometry
```luau
export type FullSafeModalLayout = {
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
    scrollBarThickness: number, -- Always 0!
}

function ResponsiveUiRules.computeFullSafeModalLayout(
    virtualW: number,
    virtualH: number,
    isTouch: boolean?
): FullSafeModalLayout
```
- **Deterministic Geometry Rules (Zero Aspect Distortion)**:
  1. `marginX = 14`, `marginY = 14`, `colGap = 14`, `bodyPad = 14`.
  2. `modalWidth = math.max(1200, virtualW - marginX * 2)`, `modalHeight = math.max(820, virtualH - marginY * 2)`.
  3. `headerHeight = 84`.
  4. **Aspect-locked Left & Center columns** (never stretch horizontally on ultrawide 20:9 phones):
     - `innerW = modalWidth - bodyPad * 2 - colGap * 2`
     - `leftColWidth = math.clamp(math.floor(modalHeight * 0.62), 560, 660)` *(keeps 4x2 Armor & 5x1 Accessory tiles cleanly 1:1 square)*
     - `centerColWidth = math.clamp(math.floor(modalHeight * 0.48), 460, 540)`
     - `rightColWidth = math.max(380, innerW - leftColWidth - centerColWidth)` *(absorbs all extra horizontal width on 20:9 mobile!)*
  5. **Fluid Inventory Bag Column Count (`1:1` Square Tiles)**:
     - Target tile width + gutter: `targetStep = if isTouch then 152 else 142` (`gutter = 12`, `bagPad = 12`).
     - `bagColumns = math.clamp(math.floor((rightColWidth - 24 + 12) / targetStep), 3, 6)`
     - `bagTileSize = math.floor((rightColWidth - 24 - (bagColumns - 1) * 12) / bagColumns)`
     - Guaranteed outputs:
       - Tablet 4:3 (`virtual = 1920 x 1440` or narrow): `bagColumns == 3` or `4`, `bagTileSize >= 100`.
       - PC 16:9 (`1920 x 1080`): `bagColumns == 4`.
       - Mobile 20:9 (`virtual ≈ 2337 x 1080` or `2450 x 1080`): `bagColumns == 5` or `6` (zero letterbox waste, zero squished icons!).
  6. **Mobile-Readable Staged Skills Sizing**:
     - `stagedRowHeight = if isTouch then 104 else 74` *(shows ~4-5 bold rows on mobile without cramming all 8 rows)*
     - `stagedTitleSize = if isTouch then 28 else 24`
     - `stagedDescSize = if isTouch then 24 else 20`
     - `scrollBarThickness = 0` *(always 0 — scrollbars hidden on all platforms)*.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] Unit tests verify `computeInlineDiff` across continuous deltas (`Up`/`Down`/`Same`), lost affixes, staged level transitions (`Max Lv.5` & excess detection), and `4+4` set bonus transitions (`Gain4`/`Lose4`/`Gain2`/`Lose2`).
- [ ] Unit tests verify `resolveCompareTargetSlot` for `Weapon`, `Armor`, `RingL`/`RingR` auto-selection + explicit override, and `Charm`.
- [ ] Unit tests verify `pickBestLoadoutUids` picks distinct top-2 rings and deterministic tie-breaks.
- [ ] Unit tests verify `computeFullSafeModalLayout` across Phone (`844×390`, `874×402`), Tablet (`1024×768`), Windowed (`960×540`), and Desktop (`1920×1080`, `2560×1440`, `3840×2160`): `leftColWidth + centerColWidth + rightColWidth + gaps <= modalWidth`, `bagColumns` expands on 20:9 mobile (`>= 5`), `scrollBarThickness == 0`, and mobile fonts stay `>= 24` design px.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter EquipmentUi` and `-Filter ResponsiveUi` and full `scripts/verify.ps1` exit 0.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-103.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (no client controllers or server files).
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 7. Implementation Result
- **Date**: 2026-12-17
- **Model**: Grok 4.7 High
- **verify.ps1**: `PASS 629/629 (75 files)`
- `EquipmentUiRules` appends `MythicDropDouble` (8 staged stats, canonical order 12) and adds `resolveCompareTargetSlot`, `computeInlineDiff` (continuous Up/Down/Same, lost affixes, staged Max Lv.5 excess, 2/4-piece set deltas), and `pickBestLoadoutUids` (grade, tier, AttackPower/MaxHP, lowest uid; top-2 distinct rings).
- `ResponsiveUiRules.computeFullSafeModalLayout` locks the left and center columns and lets the inventory column absorb extra width. PC 16:9 is 4 bag columns, 20:9 touch is 5–6, tablet is 3–4, and `scrollBarThickness` is 0. Client wiring stays in `TASK-104`.
