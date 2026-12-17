# TASK-114: Unified Right-Middle Beasts/Cages HUD Button & Equipment-Tone Full-SafeArea Pen GUI Redesign (+ Atlas Upload)

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification or visual parity after 1 retry.
- **Status**: DONE
- **Result**: HudIcons page 1 `115604129778515`, MonsterIcons page 1 `132524347497614`. Unified Beasts button + `PenModalView`, cage bag removed, carry bar grade icon, `FullSafeModalOwner` coordination. `verify.ps1` `PASS 665/665 (77 files)`. Client scripts compile under 200 locals (Lune load stops at `game:GetService`, no register error). Cage "newest" sort reuses `Pen.Sort.GradeDesc` and turns the pill cyan — no newest key in the CSV.
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Merge the separate right-middle `Beasts` and `Cage Bag` HUD buttons into one unified `Beasts` button with a live notification badge, upload the updated 56-sprite `HudIconsAtlas_1.png` (`9051..9056`) and 4-beast `MonsterIconsAtlas_1.png` via Roblox Studio MCP, and replace both legacy gold-ribbon modals (`PenBeastRoster` & `CageBag`) with a single `Equipment / Skills`-tone Full-SafeArea 9-Slice modal (`Beasts` + `Cages` tabs).

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Core/Atlases/HudIconsPages.luau` *(update `[1] = <UploadedAssetId>` for the rebuilt 56-sprite `assets/atlases/HudIcons/pages/HudIconsAtlas_1.png`)*
- `src/ReplicatedStorage/Core/Atlases/MonsterIconsPages.luau` *(update `[1] = <UploadedAssetId>` for `assets/atlases/MonsterIcons/pages/MonsterIconsAtlas_1.png` so beast portraits render live!)*
- `src/ReplicatedStorage/Core/HudIconUtil.luau` *(add `CageG1 = 9051`, `CageG2 = 9052`, `CageG3 = 9053`, `CageG4 = 9054`, `CageG5 = 9055`, `UiCageTab = 9056` and `CageIconByGrade` lookup table `1..5 -> 9051..9055`)*
- `src/ReplicatedStorage/Shared/Rules/PenUiRules.luau` *(NEW — 100% pure Luau rules: unified badge state, smart default tab selection, beast sorting/dismantle gold preview/comparison vs lowest deployed, cage bag sorting & effective tame duration + drop probability breakdown, Pen modal column split layout)*
- `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau` *(remove separate `cageBag` button dependency from Lobby HUD overlap model while keeping `openButton` at mid-right `88×88`; keep legacy fields only if needed for non-breaking references)*
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/PenModalView.luau` *(NEW — modular Full-SafeArea 9-Slice Pen modal view with dark slate header, `Beasts` & `Cages` tabs, Beast Inspector, Cage Inspector, Batch Dismantle confirm popup, zero scrollbars; keeps `PenRosterController` safely under Luau's 200 local-register limit!)*
- `src/StarterPlayer/StarterPlayerScripts/Client/PenRosterController.client.luau` *(single unified right-middle `Beasts` button with top-right count/ready badge; mounts `PenModalView`; wires `FullSafeModalOwner = "Pen"` + `FullSafeModalOpen`, `DeployMonster`, `RecallMonster`, `SwapMonster`, `AutoDeployBest`, `SetMonsterLocked`, `DismantleMonsters`, `DismantleMonstersByGrade`, and `PlaceStoredCage`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau` *(REMOVE `bagButton`, `bagModal`, `bagScroll`, `bagRows` — Cage Bag now lives inside the unified `PenModalView` `Cages` tab! Upgrade `CarryCageBar` to display the carried cage's Grade 1..5 icon `HudIconUtil.CageIconByGrade[grade]` inside a `SlotGrade1..5` mini-frame and `Carry_Banner_LabelGraded` text)*
- `src/StarterPlayer/StarterPlayerScripts/Client/EquipmentHudController.client.luau` *(coordinate `FullSafeModalOwner = "Equipment"` alongside `FullSafeModalOpen` so opening Equipment closes Pen and opening Pen closes Equipment cleanly without attribute clobbering)*
- `tests/unit/PenUiRules.spec.luau` *(NEW — comprehensive Lune tests for badge states, default tab, sorting, dismantle preview, comparison diff, cage drop percentages, and modal column layout)*
- `tests/unit/ResponsiveUiRules.spec.luau` *(update right-middle rail test to verify single unified `Beasts` button non-overlap across Phone, Tablet, Windowed, Desktop)*

### Out of Scope (Do NOT touch)
- `CageCarryRules`, `PenIdleRules`, `DataConfig`, `IdleSessionDomain`, `IdleLoopAdapter` — already completed in `TASK-113`.
- 2.25s Hatch Cutscene (`CageHatchCutsceneRules` / `CageHatchCutsceneDriver` / `PenWorldController`) — handled in `TASK-115`.
- Excel `.xlsx`/`.txt` files, `WildHunter.csv`, `LocalizationKeys.luau`, and PNGs under `assets/`.
- `Equipment` (`Gear` / `Craft` / `Skills`) tab visuals or `SkillTreeView.luau`.

## 3. Reference Visuals & Pre-Synced Assets
- **Design Spec SSOT**: `docs/PEN_GUI_AND_CAGE_SYSTEM_SPEC.md` (Sections 2, 3.1, 3.2).
- **Approved Target Mockups (Match visual hierarchy, 9-Slice cards, proportions, and colors 1:1)**:
  - **Beasts Tab (PC 16:9)**: `C:/Users/user/.gemini/antigravity/brain/df16a947-621d-4f4b-b5c1-d5b0e249aabf/wildhunter_beasts_tab_ui_mockup_v2_1797540650724.jpg`
  - **Cages Tab (PC 16:9)**: `C:/Users/user/.gemini/antigravity/brain/df16a947-621d-4f4b-b5c1-d5b0e249aabf/wildhunter_cages_tab_ui_1797540632298.jpg`
- **Rebuilt Atlases to Upload via Roblox Studio MCP (`upload_image`)**:
  1. `assets/atlases/HudIcons/pages/HudIconsAtlas_1.png` (56 sprites: `9001..9056`) -> paste AssetId into `HudIconsPages.luau` `[1]`.
  2. `assets/atlases/MonsterIcons/pages/MonsterIconsAtlas_1.png` (4 portraits: `1, 2, 3, 101`) -> paste AssetId into `MonsterIconsPages.luau` `[1]`.
- **Pre-Synced Localization Keys (already in `LocalizationKeys.luau`)**:
  - `Pen_Tab_Beasts`, `Pen_Tab_Cages`, `Pen_Header_DeployedPill`, `Pen_Header_PenCagesPill`, `Pen_Header_BagPill`, `Pen_Header_PenLevelPill`, `Pen_Sort_GoldDesc`, `Pen_Sort_GradeDesc`, `Pen_Status_Deployed`, `Pen_Status_Storage`, `Pen_Inspector_Title`, `Pen_Inspector_IncomeBreakdown`, `Pen_Inspector_PenIncome`, `Pen_Inspector_BaseRate`, `Pen_Inspector_GradeMult`, `Pen_Inspector_PenBonus`, `Pen_Inspector_CompareLowest`, `Pen_Inspector_EmptyPrompt`, `Pen_Btn_Dismantle`, `Pen_Btn_DismantleGold`, `Pen_Btn_BatchDismantle`, `Pen_Popup_BatchTitle`, `Pen_Popup_BatchBody`, `Pen_Popup_BatchUpTo`, `Pen_Toast_Locked`, `Pen_Toast_Unlocked`, `Pen_Toast_Dismantled`, `Pen_Err_LockedBeast`, `Pen_Err_NothingToDismantle`, `Pen_Cages_Section_Incubating`, `Pen_Cages_Section_Bag`, `Pen_Cages_Empty_Bag`, `Pen_Cages_Inspector_Title`, `Pen_Cages_Inspector_GradeInside`, `Pen_Cages_Inspector_GuaranteedGrade`, `Pen_Cages_Inspector_GradeMult`, `Pen_Cages_Inspector_TameTime`, `Pen_Cages_Inspector_TameTimeValue`, `Pen_Cages_Inspector_PossibleBeasts`, `Pen_Cages_Inspector_SlotsNote`, `Pen_Cages_Inspector_EmptyPrompt`, `Carry_Banner_LabelGraded`.

## 4. Specification & Data Contracts

### 4.1 `PenUiRules.luau` (Pure Luau — Zero Roblox Globals)
```luau
export type PenTabId = "Beasts" | "Cages"
export type BeastSortMode = "GoldDesc" | "GradeDesc"
export type CageSortMode = "GradeDesc" | "NewestDesc"

export type HudBadgeState = {
    visible: boolean,
    kind: "None" | "CageCount" | "CageFull" | "ReadyDot",
    count: number,
}

export type PossibleBeastEntry = {
    monsterId: number,
    probabilityPct: number, -- 0..100 rounded to 1 decimal
}

export type PenModalColumns = {
    leftWidth: number,
    rightWidth: number,
    gap: number,
    beastTileSize: number,
    beastColumns: number,
    cageTileSize: number,
    cageColumns: number,
    incubatingSlotSize: number,
}

function PenUiRules.computeHudBadge(
    storedCageCount: number,
    cageMaxSlots: number,
    readyPenCageCount: number
): HudBadgeState

function PenUiRules.resolveDefaultTab(
    deployedCount: number,
    storageCount: number,
    storedCageCount: number
): PenTabId

function PenUiRules.computeModalColumns(
    modalWidth: number,
    modalHeight: number,
    isCompact: boolean
): PenModalColumns

function PenUiRules.sortBeasts(
    beasts: { PenIdleRules.MonsterInstance },
    config: PenIdleRules.PenConfig,
    penLevel: number,
    sortMode: BeastSortMode
): { PenIdleRules.MonsterInstance }

function PenUiRules.sortStoredCages(
    cages: { CageCarryRules.StoredCage },
    fallbackGradesByEggId: { [number]: number },
    sortMode: CageSortMode
): { CageCarryRules.StoredCage }

function PenUiRules.computeEffectiveTameSeconds(
    baseHatchSeconds: number,
    penHatchSpeedMult: number
): number

function PenUiRules.computePossibleBeasts(
    monsterWeights: { WeightedRollRules.WeightedEntry }
): { PossibleBeastEntry }

function PenUiRules.computeDismantlePreview(
    beasts: { PenIdleRules.MonsterInstance },
    deployedUids: { [string]: boolean },
    maxGradeId: number,
    config: PenIdleRules.PenConfig,
    dismantleGoldSec: number
): (number, number) -- (eligibleCount, totalGold)

function PenUiRules.findLowestDeployed(
    deployed: { PenIdleRules.MonsterInstance },
    config: PenIdleRules.PenConfig,
    penLevel: number
): PenIdleRules.MonsterInstance?
```

### 4.2 Visual & Interaction Requirements (Exact Match to Mockups & `Equipment / Skills` Tone)
1. **Studio MCP Asset Upload First**:
   - Upload `assets/atlases/HudIcons/pages/HudIconsAtlas_1.png` (56 sprites) -> set `[1]` in `HudIconsPages.luau`.
   - Upload `assets/atlases/MonsterIcons/pages/MonsterIconsAtlas_1.png` (4 portraits) -> set `[1]` in `MonsterIconsPages.luau`.
   - Update `HudIconUtil.luau` with `CageG1..CageG5` (`9051..9055`), `UiCageTab` (`9056`), and `CageIconByGrade`.
2. **Full-SafeArea 9-Slice Shell (`PenModalView.luau`)**:
   - Mount inside `PenRosterController`'s `ResponsiveCanvas` root using `PanelModal` 9-Slice (`UiSkinAssets`), anchored at `AnchorPoint(0.5, 0)`, `Position(0.5, 0, 0, shellLayout.modalTop)` via `ResponsiveUiRules.computeFullSafeModalLayout(metrics.virtualWidth, metrics.virtualHeight, metrics.isCompact, topInsetDesignPx)` — **ZERO overlap with Roblox TopBar**!
   - Dark slate header bar (`#151E32`, `84px` tall, `2px` `#090D16` divider): **NO gold/yellow header ribbon!**
   - Left tabs: `Beasts` (Emerald when active, Paw icon `9005`) + `Cages` (Cyan when active, Cage icon `9056` + top-right count pill when `#cageInventory > 0`).
   - Right header pills (`PanelInset`):
     - On `Beasts` tab: `[Gold Icon + "+Gold/s"]` + `["{deployed} / {max} Deployed"]` + Crimson `X` (`9050`).
     - On `Cages` tab: `["Pen Cages {count} / {max}"]` + `["Bag {count} / {max}"]` + Crimson `X` (`9050`).
   - Every `ScrollingFrame` sets **`ScrollBarThickness = 0`**. Every localized label sets `AutoLocalize = false` and `ResponsiveCanvas.fitText(..., maxPx, 8)`.
3. **`Beasts` Tab (Matches `wildhunter_beasts_tab_ui_mockup_v2_1797540650724.jpg`)**:
   - Left column (`~66%`):
     - Top `PanelCard` (`DEPLOYED IN PEN · {count} / {max}`): `Pen Lv.{level} · ×{mult}` pill + `Auto Best` (`Reward` Gold `PopButton`); recessed `PanelInset` grid rendering exact `penSlotsMax` square slots (`SlotGrade1..5` + `MonsterIconUtil` portrait + `E` badge + `UiLock` icon + bottom `+Gold/s` pill for occupied; `SlotEmpty` + faded Paw `9005` silhouette for empty slots; `SlotSelected` on selected beast).
     - Bottom `PanelCard` (`TAMED STORAGE · {count}`): Sort toggle pill (`Gold/s ↓` / `Grade ↓`) + `Batch Dismantle` (`Danger` Crimson `PopButton`); optional cyan Swap Banner when swapping; recessed `PanelInset` fluid grid (`ScrollBarThickness = 0`) of stored beasts.
   - Right column (`~34%`, Persistent `Beast Inspector` `PanelCard`):
     - Top: `96×96` `SlotGrade1..5` portrait + Beast Name + Grade pill (`GradeDataSheet.ColorHex`) + Status pill (`Deployed` / `In Storage`) + top-right Lock toggle button (`UiLock`/`UiUnlock` -> fires `SetMonsterLocked`).
     - Middle `PanelInset` (`INCOME BREAKDOWN`): `Pen Income` (Gold icon `9008`), `Base Rate` (`9044`), `Grade Multiplier`, `Pen Bonus`, plus `vs Lowest Deployed` diff when inspecting a Storage beast while Pen is full.
     - Footer: 2 equal-width 9-Slice `PopButton`s:
       - Deployed: `[Recall]` (`Neutral`) + `[Swap]` (`Action` Cyan).
       - Storage: `[Deploy]` (`Primary` Emerald, or `[Swap]` Cyan when Pen is full -> swaps with lowest deployed or enters swap) + `[Dismantle (+Gold)]` (`Danger` Crimson, disabled when locked).
   - **Batch Dismantle Modal Popup (`ZIndex = 40`)**: Lets player pick `Up to Common / Rare / Epic / Legendary` showing live `(count · +Gold)` preview from `PenUiRules.computeDismantlePreview`, then fires `DismantleMonstersByGrade`.
4. **`Cages` Tab (Matches `wildhunter_cages_tab_ui_1797540632298.jpg`)**:
   - Left column (`~66%`):
     - Top Compact `PanelCard` (`INCUBATING IN PEN · {count} / {max}`): single row of `maxEggQueue` (`8`) compact slots in `PanelInset`: occupied slots show `SlotGrade1..5` (using `CageCarryRules.resolveCageVisualGrade(egg.rolledGradeId, eggGradeId)`) + `HudIconUtil.CageIconByGrade[grade]` + live ticking countdown (`2:21` amber + mini cyan progress bar, or emerald `READY!`); empty slots show `SlotEmpty` + faded cage silhouette (`9056`).
     - Bottom `PanelCard` (`CAGE BAG · {count} / {max}`): Sort toggle pill (`Grade ↓` / `Newest ↓`) + recessed `PanelInset` fluid grid (`ScrollBarThickness = 0`) of stored cages, each showing `SlotGrade1..5` + `HudIconUtil.CageIconByGrade[grade]` + bottom grade pill + `SlotSelected`.
   - Right column (`~34%`, Persistent `Cage Inspector` `PanelCard`):
     - Top: `96×96` `SlotGrade1..5` Grade Cage icon + Cage Name + `{grade} Beast Inside` pill.
     - Middle `PanelInset` (`CAGE DETAILS`): `Guaranteed Grade`, `Tame Time` (effective duration with `penHatchSpeedMult`), and `POSSIBLE BEASTS` list (mini `MonsterIconUtil` portrait + Beast Name + `%`).
     - Footer: Wide `Primary` Emerald `Place in Pen` `PopButton` (`PlaceStoredCage`) + `{count} / {max} Pen Cage Slots Used` note (disabled when `#eggs >= maxEggQueue`).
5. **Unified HUD & Carry Bar (`IdleHudController` + `PenRosterController` + `EquipmentHudController`)**:
   - Remove `bagButton`, `bagModal`, `bagScroll`, `bagRows` from `IdleHudController.client.luau`.
   - Upgrade `CarryCageBar` in `IdleHudController`: add a `44×44` `SlotGrade1..5` + `HudIconUtil.CageIconByGrade[grade]` preview box on the left and format label with `Carry_Banner_LabelGraded` (`Carrying: [{grade}] {name}`).
   - Coordinate `FullSafeModalOwner` (`"Equipment"` | `"Pen"` | `"Cutscene"` | `nil`) + `FullSafeModalOpen` across `EquipmentHudController` and `PenRosterController`.
   - Verify both `PenRosterController.client.luau` and `PenModalView.luau` compile cleanly under Luau's 200 local-register limit.

## 5. Acceptance Criteria (Automated Tests Only + Studio Asset Upload)
- [x] Rebuilt 56-sprite `HudIconsAtlas_1.png` and 4-portrait `MonsterIconsAtlas_1.png` uploaded via Studio MCP and registered in `HudIconsPages.luau` and `MonsterIconsPages.luau`.
- [x] `HudIconUtil.Ids` exposes `CageG1..CageG5` (`9051..9055`), `UiCageTab` (`9056`), and `CageIconByGrade`.
- [x] `tests/unit/PenUiRules.spec.luau` verifies HUD badge states (`None`/`CageCount`/`CageFull`/`ReadyDot`), default tab logic, beast/cage sorting, effective tame time, monster probability percentages, batch dismantle preview (ignoring locked & deployed), and column layout math.
- [x] `IdleHudController.client.luau` has ZERO separate `OpenCageBag` HUD button or `CageBag` modal; `PenRosterController` owns the single unified right-middle `Beasts` button and Full-SafeArea `PenModalView`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content checks + all `lune` tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/PenUiRules.luau`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-114.md, docs/PEN_GUI_AND_CAGE_SYSTEM_SPEC.md, and inspect both approved 16:9 mockups referenced in Section 3.
First upload `assets/atlases/HudIcons/pages/HudIconsAtlas_1.png` (56 sprites) and `assets/atlases/MonsterIcons/pages/MonsterIconsAtlas_1.png` (4 portraits) via Roblox Studio MCP (`upload_image`) and update `HudIconsPages.luau`, `MonsterIconsPages.luau`, and `HudIconUtil.luau`.
Then implement `PenUiRules.luau` + tests, `PenModalView.luau` (matching both mockups 1:1 with 9-Slice skins, dark slate header, Beasts & Cages tabs, Beast/Cage Inspectors, Batch Dismantle popup, zero scrollbars, TopBar clearance), update `PenRosterController.client.luau`, remove the duplicate `OpenCageBag` button/modal from `IdleHudController.client.luau` (and upgrade CarryCageBar with grade cage icon), and add `FullSafeModalOwner` coordination in `EquipmentHudController.client.luau`.
Do NOT modify server files, Excel sheets, WildHunter.csv, or cutscene code (TASK-115).
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, confirm all client scripts compile cleanly under 200 local registers, and report changed files, uploaded AssetIds, and test summary concisely.
```
