# WildHunter — Unified Pen GUI, Grade-Tiered Capture Cage & Hatch Cutscene Spec

> **Status**: Approved Design & Content Sync Complete (Cursor Tickets: `TASK-113`, `TASK-114`, `TASK-115`)
> **Tone & Visual System**: Style 1 Deep Slate Action Pop (`docs/UI_GUIDELINES.md`, matching `Equipment / Craft / Skills` 9-Slice Full-SafeArea modals)

---

## 1. Overview & 4 Core Pillars

This specification formalizes the production **1F Pen & Capture Cage experience** across four integrated pillars:

1. **Unified Right-Middle HUD Entry**: Merge the separate right-side `Beasts` (paw) button and `Cage Bag` (bars + count) button into **one single square `Beasts` button (`88×88` design px)** with a smart top-right notification badge (stored cage count when `#cageInventory > 0`, or ready-to-hatch emerald dot when a Pen cage is ready).
2. **`Equipment / Skills`-Tone Full-SafeArea Pen Modal (`Beasts` + `Cages` Tabs)**: Replace both legacy gold-ribbon `ModalShell` modals (`PenBeastRoster` & `CageBag`) with a single Full-SafeArea 9-Slice modal (`PanelModal` / `PanelCard` / `PanelInset` / `SlotGrade1..5` / `SlotEmpty` / `SlotSelected`) strictly clearing Roblox TopBar (`computeFullSafeModalLayout`), with **0px scrollbars** and live monster portraits (`MonsterIconsAtlas_1.png`) + 5-grade cage icons (`HudIconsAtlas_1.png` `9051..9056`).
3. **Pre-Rolled Beast Grade Visible on Cage Acquisition (`G1..G5`)**: Roll the cage's `rolledGradeId` (`1..5`) **at the moment of acquisition** (Boss clear drop / Studio F7 cheat / `placeEgg`) from `EggDataSheet.MonsterGradeWeights`, persist it seamlessly across **Overhead Carry → Cage Bag → 1F Pen Pad → Hatch**, and expose its true 5-grade appearance (`CaptureCage_G1..G5` 3D visuals + grade aura/smoke/light + `HudIcons 9051..9055` + `SlotGrade1..5` frames) at every stage. Opening the cage uses `rolledGradeId` directly so a Mythic (`G5`) cage **always** yields a Mythic beast!
4. **~2.25s Capture Cage Hatch Cutscene**: When opening a ready cage in the 1F Pen, play a juicy ~2.25-second cinematic sequence — **hide all HUD/prompts, lock all user movement & combat input until completion, smooth heroic camera push-in + letterbox bars, 3-beat escalating cage wobble/shiver, grade-colored Poof/Shockwave explosion + beast pop-in reveal + sleek Grade Reveal caption pill, and smooth camera/input restoration** (with guaranteed failsafe cleanup).

---

## 2. Approved Visual References & Synced Content Assets

### 2.1 Approved UI Mockups (16:9 PC Reference)
- **Beasts Tab (`PenModalView` — Tab 1)**:
  `C:/Users/user/.gemini/antigravity/brain/df16a947-621d-4f4b-b5c1-d5b0e249aabf/wildhunter_beasts_tab_ui_mockup_v2_1797540650724.jpg`
- **Cages Tab (`PenModalView` — Tab 2)**:
  `C:/Users/user/.gemini/antigravity/brain/df16a947-621d-4f4b-b5c1-d5b0e249aabf/wildhunter_cages_tab_ui_1797540632298.jpg`

### 2.2 Synced Excel Data Sheets & Sprite Atlases (Completed by Antigravity)
- **`ItemDataSheet.xlsx` + `assets/atlases/HudIcons/pages/HudIconsAtlas_1.png`** (rebuilt to **56 sprites**, `128×128`, `8×8`, Page 1):
  | Id | Code | Role | Grade Color |
  |---|---|---|---|
  | `9051` | `HUD_CAGE_G1` | Common Wood & Rope Capture Cage icon | `#B8C0CC` |
  | `9052` | `HUD_CAGE_G2` | Rare Riveted Iron + Blue Mist Cage icon | `#3B82F6` |
  | `9053` | `HUD_CAGE_G3` | Epic Heavy Forged Iron + Violet Seal Cage icon | `#A855F7` |
  | `9054` | `HUD_CAGE_G4` | Legendary Beast Bone & Golden Rune Cage icon | `#F59E0B` |
  | `9055` | `HUD_CAGE_G5` | Mythic Sovereign Obsidian & Crimson Core Cage icon | `#EF4444` |
  | `9056` | `HUD_UI_CAGE_TAB` | Stylized Capture Cage tab icon | Cyan `#06B6D4` |
- **`assets/atlases/MonsterIcons/pages/MonsterIconsAtlas_1.png`** (4 portraits: `1` Moss Slime, `2` Fang Boar, `3` Cave Stalker, `101` Ash Wyvern — ready for Studio MCP upload into `MonsterIconsPages.luau` in `TASK-114`).
- **`SoundDataSheet.xlsx`** (synced to `.txt`):
  - `35` (`CageWobble`): Cage wobble/rattle anticipation beat (`Volume = 0.68`, `PlaybackSpeed = 0.95..1.28`).
  - `36` (`CageRevealHigh`): High-grade Legendary/Mythic celebratory fanfare (`Volume = 0.9`, `PlaybackSpeed = 1.08..1.14`).
- **`ConstDataSheet.xlsx`** (synced to `.txt`):
  - `CageHatchCutsceneDurationSec = 2.25` (total hatch cutscene duration in seconds).
- **`src/localization/WildHunter.csv`** (synced to `WildHunter.rojo.csv` & `LocalizationKeys.luau`, **613 keys**, EN + KO complete):
  - `Pen_Tab_Beasts`, `Pen_Tab_Cages`, `Pen_Header_*`, `Pen_Sort_*`, `Pen_Status_*`, `Pen_Inspector_*`, `Pen_Btn_Dismantle*`, `Pen_Btn_BatchDismantle`, `Pen_Popup_Batch*`, `Pen_Toast_Locked/Unlocked/Dismantled`, `Pen_Err_LockedBeast/NothingToDismantle`, `Pen_Cages_*`, `Carry_Banner_LabelGraded`, `Cutscene_Cage_*`.

---

## 3. Feature Specifications

### 3.1 Unified Right-Middle HUD & Modal Coordination
- **Single HUD Entry (`PenRosterController`)**:
  - Anchored at `AnchorPoint(1, 0.5)`, `Position(1, -24, 0.40, 0)`, `Size(88, 88)` (`ResponsiveUiRules.PEN_ROSTER_HUD`).
  - Uses `PopButton` (`variant = "Reward"`) with `HudIconUtil.Ids.Beasts` (`9005`).
  - Top-right badge overlay (`ZIndex` above button):
    - If `#cageInventory > 0`: Pill badge showing `tostring(#cageInventory)` (Cyan `#06B6D4` normally, Crimson `#EF4444` when `#cageInventory >= cageInventoryMaxSlots`).
    - Else if any placed cage in `snapshot.eggs` is ready (`serverNow >= egg.hatchReadyAt`): Emerald (`#22C55E`) circular notification dot (`16×16` design px, `#090D16` stroke).
    - Else: hidden.
- **Remove Legacy `OpenCageBag` & `bagModal` from `IdleHudController`**:
  - `IdleHudController` no longer creates a second right-rail button or `CageBag` modal.
  - `IdleHudController` upgrades `CarryCageBar` to display the carried cage's **Grade-tiered icon (`9051..9055`) inside a `SlotGrade1..5` mini-frame** and grade-prefixed label (`Carry_Banner_LabelGraded`: `Carrying: [Mythic] Wyvern Bone-Rune Cage`).
- **Safe Full-SafeArea Ownership (`FullSafeModalOwner` Attribute)**:
  - Introduce `LocalPlayer:SetAttribute("FullSafeModalOwner", "Equipment" | "Pen" | "Cutscene" | nil)` paired with `LocalPlayer:SetAttribute("FullSafeModalOpen", owner ~= nil)`.
  - Opening Pen sets `FullSafeModalOwner = "Pen"`, `FullSafeModalOpen = true`. Closing Pen clears both **only if** `FullSafeModalOwner == "Pen"`.
  - Opening Equipment sets `FullSafeModalOwner = "Equipment"`, `FullSafeModalOpen = true`, causing Pen to close cleanly if open (and vice versa).
  - Starting the Hatch Cutscene sets `FullSafeModalOwner = "Cutscene"`, `FullSafeModalOpen = true`, closing any open modal and hiding every gameplay HUD + Settings TopBar gear until the cutscene ends.

### 3.2 Full-SafeArea Pen Modal Layout (`Beasts` & `Cages` Tabs)
- Anchored via `ResponsiveUiRules.computeFullSafeModalLayout(metrics.virtualWidth, metrics.virtualHeight, metrics.isCompact, topInsetDesignPx)` at `AnchorPoint(0.5, 0)`, `Position(0.5, 0, 0, layout.modalTop)` so Roblox TopBar (`[Roblox][=][Chat][Gear]`) is **never overlapped** on PC, Tablet, or Mobile.
- **Dark Slate Header Bar (`#151E32`, `84px` tall, `2px` `#090D16` divider)**:
  - Left: 2 glossy 9-Slice Pop Tabs:
    - `Beasts` (Active = `Primary` Emerald, Inactive = `Neutral` Slate; `HudIconUtil.Ids.Beasts`).
    - `Cages` (Active = `Action` Cyan, Inactive = `Neutral` Slate; `HudIconUtil.Ids.UiCageTab` `9056` + cyan/crimson count badge when `#cageInventory > 0`).
  - Right: 2 `PanelInset` pills + Crimson `X` (`HudIconUtil.Ids.UiCloseX`):
    - On `Beasts` tab: `[Gold Icon + "+5.91K/s"]` + `["4 / 7 Deployed"]`.
    - On `Cages` tab: `["Pen Cages 2 / 8"]` + `["Bag 5 / 20"]`.
- **Smart Default Tab**:
  - If opening fresh with `#deployedMonsters == 0 and #inventoryMonsters == 0 and #cageInventory > 0`, default to `"Cages"`; otherwise default to `"Beasts"`.
- **Tab 1 — `Beasts` (Left `~66%` / Right `~34%` Inspector)**:
  - **Top Card (`DEPLOYED IN PEN · {count} / {max}`)**:
    - Header: Title + `Pen Lv.{level} · ×{mult}` pill + **`Auto Best`** (`Reward` Gold 9-Slice `PopButton`).
    - Recessed `PanelInset` grid (`ScrollBarThickness = 0`): renders exact `penSlotsMax` square slots (`SlotGrade1..5` + `MonsterIconUtil` portrait + `E` badge + `UiLock` badge + bottom `+Gold/s` pill for occupied; `SlotEmpty` + faded paw silhouette for open slots). Selected slot shows `SlotSelected` overlay.
  - **Bottom Card (`TAMED STORAGE · {count}`)**:
    - Header: Title + Sort toggle pill (`Gold/s ↓` / `Grade ↓`) + **`Batch Dismantle`** (`Danger` Crimson `PopButton`, opens clean in-modal confirmation popup with Grade `1..4` cap choices — never dismantles deployed or locked beasts!).
    - Optional cyan **Swap Banner** when in Swap Mode (`Select a stored beast to swap with {name}` + `[Cancel]`).
    - Recessed `PanelInset` fluid tile grid (`ScrollBarThickness = 0`, 4–6 columns responsive): `SlotGrade1..5` + portrait + `+Gold/s` + `UiLock` + `SlotSelected`.
  - **Right Persistent Beast Inspector (`PanelCard`)**:
    - Top: `96×96` `SlotGrade1..5` portrait + Beast Name + Grade pill (`GradeDataSheet.ColorHex`) + Status pill (`Deployed` / `In Storage`) + Top-Right **Lock/Unlock toggle button** (`SetMonsterLocked`, `UiLock`/`UiUnlock`).
    - Middle `PanelInset` (`INCOME BREAKDOWN`): `Pen Income` (Gold icon `9008`), `Base Rate` (`9044`), `Grade Multiplier`, `Pen Bonus`, plus `vs Lowest Deployed` diff when inspecting a Storage beast while Pen is full!
    - Footer: 2 equal-width 9-Slice `PopButton`s:
      - Deployed: `[Recall]` (`Neutral`) + `[Swap]` (`Action` Cyan).
      - Storage (open slot): `[Deploy]` (`Primary` Emerald) + `[Dismantle (+Gold)]` (`Danger` Crimson, disabled when locked).
      - Storage (Pen full): `[Swap]` (`Action` Cyan, swaps with lowest deployed or enters swap) + `[Dismantle (+Gold)]` (`Danger` Crimson, disabled when locked).
- **Tab 2 — `Cages` (Left `~66%` / Right `~34%` Inspector)**:
  - **Top Compact Strip Card (`INCUBATING IN PEN · {count} / {max}`)**:
    - Single-row recessed `PanelInset` showing `maxEggQueue` (`8`) compact slots:
      - Occupied slot: `SlotGrade1..5` (using `egg.rolledGradeId`) + `HudIconUtil.Ids.CageG1..G5` (`9051..9055`) + live ticking countdown (`2:21` amber + mini cyan bar, or `READY!` emerald!).
      - Empty slot: `SlotEmpty` + faded cage silhouette (`9056`, `ImageTransparency = 0.72`).
  - **Bottom Main Card (`CAGE BAG · {count} / {max}`)**:
    - Header: Title + Sort toggle pill (`Grade ↓` / `Newest ↓`).
    - Recessed `PanelInset` fluid grid (`ScrollBarThickness = 0`): `SlotGrade1..5` (using `cage.rolledGradeId`) + `HudIconUtil.Ids.CageG1..G5` + bottom grade-colored pill (`Mythic`..`Common`) + `SlotSelected`.
  - **Right Persistent Cage Inspector (`PanelCard`)**:
    - Top: `96×96` `SlotGrade1..5` Grade Cage icon (`9051..9055`) + Cage Name + `{grade} Beast Inside` colored badge.
    - Middle `PanelInset` (`CAGE DETAILS`):
      - `Guaranteed Grade`: `{grade} (×{mult} Gold/s)` in grade color.
      - `Tame Time`: Effective duration (`HatchSeconds / penHatchSpeedMult`) + `(×{speed} Pen)` badge.
      - `POSSIBLE BEASTS`: Rows showing mini `MonsterIconUtil` portrait + Beast Name + exact probability `%` computed from `EggDataSheet.MonsterWeights`.
    - Footer: Wide `Primary` Emerald **`Place in Pen`** `PopButton` (`PlaceStoredCage`) + `{count} / {max} Pen Cage Slots Used` caption (disabled if `#eggs >= maxEggQueue`).

### 3.3 Grade-Tiered Capture Cage Persistence & 3D Visual Contract (`TASK-113`)
- **Backwards-Compatible Optional Field on DataStore Schema v5** (zero schema version bump required):
  - `ProfileCarriedCage.rolledGradeId: number?` (`1..5`)
  - `ProfileStoredCage.rolledGradeId: number?` (`1..5`)
  - `ProfileEgg.rolledGradeId: number?` (`1..5`)
  - Validation in `DataConfig.luau`: `value.rolledGradeId == nil or isGradeId(value.rolledGradeId)`.
- **Acquisition Roll**:
  - `IdleSessionDomain.rollCageGrade(eggId, config, rng) -> number` rolls `1..5` from `eggCfg.gradeWeights` (falling back to `eggCfg.gradeId` or `1` if weights are empty).
  - Called immediately inside `IdleLoopAdapter.startCarryCage`, `grantDroppedEgg`, and `placeStarterEgg`, passing `rolledGradeId` into `startCarryCage` / `placeEgg`.
- **Propagation**:
  - `storeCarriedCage` copies `carryingCage.rolledGradeId` -> `StoredCage.rolledGradeId`.
  - `placeCarriedCageInPen` / `placeStoredCageInPen` copies `rolledGradeId` -> `IncubatingEgg.rolledGradeId`.
  - `PenIdleRules.hatchEgg`: if `egg.rolledGradeId` is a valid integer in `1..5`, **assign `gradeId = egg.rolledGradeId`** without consuming an extra grade roll! Only roll `gradeWeights` for legacy saves where `egg.rolledGradeId == nil`.
- **3D Visual Exposure (`IdleLoopAdapter` & `VfxManager`)**:
  - Effective visual grade: `resolveCageVisualGrade(rolledGradeId, fallbackEggGradeId) -> 1..5`.
  - Both `syncCarryVisual` (overhead carried cage) and `refreshVisuals` (1F Pen pad cage) pass `effectiveGrade` into `buildCaptureCageVisual`.
  - **Prefab + Grade Aura Enhancement**: When `PrefabRegistry.clone("CaptureCage_G" .. grade)` succeeds, STILL ensure `VFX_Origin` hosts grade-colored smoke/aura + `PointLight` (using `GradeDataSheet.ColorHex`) if the prefab doesn't already include them, and set `CageGradeId` attribute on the cage model & core so client `PenWorldController` tints the nameplate border/badge to match `GradeDataSheet.ColorHex`!
  - Fix `VfxManager.luau`'s `GRADE_COLORS` table to match `GradeDataSheet.ColorHex` (`#B8C0CC`, `#3B82F6`, `#A855F7`, `#F59E0B`, `#EF4444`).
- **Hatch Event Payload on `IdleStateSync`**:
  - When `HatchEgg` succeeds, attach `hatchedResult = { uid, monsterId, gradeId, eggId, slotIndex, destination }` on the `IdleStateSync` payload so the client triggers the Hatch Cutscene cleanly with zero extra RemoteEvents.

### 3.4 ~2.25s Capture Cage Hatch Cutscene (`TASK-115`)
- **Pure Timing & Kinematics Contract (`CageHatchCutsceneRules.luau`, total `2.25s`, driven by `ConstDataSheet.CageHatchCutsceneDurationSec`)**:
  | Phase | Normalized `u` (`0..1`) | Time (`2.25s`) | Camera / Cage / FX Behavior |
  |---|---|---|---|
  | `Approach` | `0.00 → 0.155` | `0.00s → 0.35s` | Smooth cubic ease-out camera glide to low-angle heroic shot in front of cage (`11` studs front, `3.8` studs up, `FOV 70 → 56`); top/bottom dark cinematic letterbox bars (`7%` height) slide in. |
  | `Wobble` | `0.155 → 0.533` | `0.35s → 1.20s` | **3 escalating comic-juicy wobble beats**: Beat 1 (`±12°` roll, `0.35` stud hop, `CageWobble` SFX); Beat 2 (`±20°` roll, `0.65` stud hop, sparks, `FOV 56 → 50`, `CageWobble` SFX); Beat 3 (`±26°` rapid shiver, cage swells `1.0 → 1.16×` scale, blinding grade core glow, light shaft on G4–G5). |
  | `PopReveal` | `0.533 → 0.778` | `1.20s → 1.75s` | **Pop!** Cutscene cage vanishes; grade-colored `VFX_Cage_Open` + oversized `VfxManager.spawnPoofCloud` + shockwave ring + `CageOpen` SFX (+ `CageRevealHigh` fanfare on G4–G5!) + camera recoil (`FOV 50 → 64 → 58` + short damped shake). Beast pops in (`0.05 → 1.15 → 1.0` `easeOutBack`) facing camera with celebratory hop! Sleek Grade Reveal pill fades in at bottom-center (`TAMED! · Mythic · Ash Wyvern · +4.18K/s`). |
  | `Settle` | `0.778 → 1.000` | `1.75s → 2.25s` | Letterbox & reveal pill fade out; camera smoothly lerps back to player follow frame; at `u = 1.0`, restore `CameraType = Custom`, `FOV = 70`, re-enable all inputs/HUD/prompts, and hand off beast to normal Pen roaming (or poof away temporary preview if `destination == "Inventory"`). |
- **Strict Input Lock & Failsafe Guarantees**:
  - On start: Set `FullSafeModalOwner = "Cutscene"`, `FullSafeModalOpen = true`, `InputLockedByCutscene = true`; disable `ProximityPromptService.Enabled = false`; bind high-priority `ContextActionService` sink (`WildHunterCageCutsceneSink`) covering all movement/combat/interact keys & gamepad buttons; disable Roblox `PlayerModule:GetControls():Disable()` (safe `pcall`) + `WalkSpeed = 0` via `CombatController`.
  - **Guaranteed Recovery (`cleanup()`)**: Restores camera, `FOV`, `ProximityPromptService`, `PlayerModule` controls, `ContextActionService`, and player attributes unconditionally on: (a) normal completion at `2.25s`, (b) hard watchdog timeout (`duration + 1.25s`), (c) player entering a Dungeon (`ActiveFloor > 0`), (d) `CharacterRemoving`, or (e) script `Destroying`.

---

## 4. Implementation Roadmap (Sequential Cursor Tickets)

| Ticket | Title | Recommended Model | Primary Deliverables |
|---|---|---|---|
| **`TASK-113`** | Pre-Rolled Beast Grade on Capture Cage Acquisition & 5-Grade 3D Visuals | `Grok 4.7 High` | `CageCarryRules`, `PenIdleRules`, `DataConfig`, `IdleSessionDomain`, `IdleLoopAdapter`, `VfxManager`, unit tests |
| **`TASK-114`** | Unified Beasts/Cages HUD Button & Equipment-Tone Pen Modal (+ Atlas Upload) | `Grok 4.7 High` | Upload `HudIconsAtlas_1` & `MonsterIconsAtlas_1` via Studio MCP; `PenUiRules`, `ResponsiveUiRules`, `PenModalView`, `PenRosterController`, `IdleHudController`, `EquipmentHudController`, unit tests |
| **`TASK-115`** | 2.25s Capture Cage Hatch Cutscene (Input Lock, Camera, Wobble, Poof & Reveal) | `Grok 4.7 High` | `CageHatchCutsceneRules`, `CageHatchCutsceneDriver`, `PenWorldController`, `CombatController`, `SettingsController`, unit tests |
