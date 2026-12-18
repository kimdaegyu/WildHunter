# TASK-118: First-Entry UI Resource Preloading & Skills Modal Frame Preload Gate

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Infra

## 1. Goal (1-2 sentences)
Preload all 9-Slice UI skins (`UiSkinAssets`) and sprite atlas pages (`HudIconUtil`, `EquipIconUtil`, `ItemIconUtil`, `MonsterIconUtil`) during the first-entry `LoadingScreen` before gameplay starts, and add a panel-skin readiness gate when opening the Skills GUI so its background frame never pops in after the skill nodes.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/PreloadRules.luau` *(extend `PreloadStage` with `"Ui"`, support optional `uiDone`/`uiTotal` 3-category weighting in `computeProgress` with full backward compatibility, and add pure `formatImageAssetIds` helper)*
- `src/ReplicatedStorage/Core/UiAssetPreloader.luau` *(NEW — mirrors `SoundPreloader.luau`; collects all `UiSkinAssets` + atlas page asset IDs, preloads via `ContentProvider:PreloadAsync` in batches, and exposes `isPanelSkinsLoaded()` / `ensurePanelSkinsLoaded(timeoutSec?)`)*
- `src/ReplicatedFirst/LoadingScreen.client.luau` *(add UI preload stage between Audio and Animations, displaying `LocalizationKeys.Loading_Stage_Ui` and weighted progress before setting `ClientAssetsLoaded = true`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/EquipmentHudController.client.luau` *(gate first `Skills` open/tab switch on `UiAssetPreloader.ensurePanelSkinsLoaded(1.5)` if panel skins have not finished preloading yet, with a cancellation token against rapid toggle races)*
- `tests/unit/PreloadRules.spec.luau` *(add unit tests for 3-category Audio+UI+Anim progress weighting, `"Ui"` stage selection, zero-total redistribution, and `formatImageAssetIds`)*

### Out of Scope (Do NOT touch)
- `IdleHudController.client.luau`, `DiabloHudBar.luau`, `CombatController.client.luau`, `LobbySignboardController.client.luau` (handled in `TASK-117`).
- Boss cutscenes and dungeon scripts (handled in `TASK-119`).
- `SkillTreeView.luau` layout/visuals, `UiSkinAssets.luau` asset IDs, `SoundPreloader.luau`.
- Excel `.xlsx`/`.txt`, `WildHunter.csv`, `LocalizationKeys.luau` (`LocalizationKeys.Loading_Stage_Ui` is ALREADY pre-synced by Antigravity!).

## 3. Pre-Synced Keys (Do NOT edit CSV)
- `LocalizationKeys.Loading_Stage_Ui` -> EN `"Loading UI assets ({done}/{total})..."` / KO `"UI 리소스 로딩 중 ({done}/{total})..."` *(already generated in `LocalizationKeys.luau`)*

## 4. Specification & Data Contracts

### 4.1 `PreloadRules.luau` (Pure Luau — Zero Roblox Globals)
1. **Types & Constants**:
   ```luau
   export type PreloadStage = "Init" | "Audio" | "Ui" | "Animations" | "Ready"
   ```
   Keep existing constants unchanged (`DEFAULT_TIMEOUT_SEC = 12`, `DEFAULT_BATCH_SIZE = 6`, `AUDIO_WEIGHT = 0.70`, `ANIMATION_WEIGHT = 0.30`) and add 3-category weights:
   - `THREE_STAGE_AUDIO_WEIGHT = 0.45`
   - `THREE_STAGE_UI_WEIGHT = 0.30`
   - `THREE_STAGE_ANIM_WEIGHT = 0.25`
2. **`PreloadRules.computeProgress(audioDone: number, audioTotal: number, animDone: number, animTotal: number, uiDone: number?, uiTotal: number?): ProgressSnapshot`**:
   - **Backward Compatibility**: When `uiDone == nil and uiTotal == nil`, behave **identically** to the existing 2-category formula (`0.70 / 0.30`) so every existing test passes untouched.
   - **3-Category Mode** (when `uiDone ~= nil or uiTotal ~= nil`):
     - Sanitize `safeAudioTotal`, `safeUiTotal`, `safeAnimTotal` (`nonNegative`), clamp each `done` to `[0, total]`.
     - If all three totals `<= 0` -> `{ ratio = 1, percent = 100, stage = "Ready" }`.
     - Compute active weight sum across categories with `total > 0`:
       - `wAudio = if safeAudioTotal > 0 then 0.45 else 0`
       - `wUi = if safeUiTotal > 0 then 0.30 else 0`
       - `wAnim = if safeAnimTotal > 0 then 0.25 else 0`
       - `wSum = wAudio + wUi + wAnim`
       - `ratio = math.clamp((audioRatio * wAudio + uiRatio * wUi + animRatio * wAnim) / wSum, 0, 1)`
     - `percent = math.clamp(math.floor(ratio * 100 + 0.5), 0, 100)`
     - Stage selection order:
       - `ratio >= 1` -> `"Ready"`
       - `safeAudioTotal > 0 and safeAudioDone < safeAudioTotal` -> `"Audio"`
       - `safeUiTotal > 0 and safeUiDone < safeUiTotal` -> `"Ui"`
       - `safeAnimTotal > 0 and safeAnimDone < safeAnimTotal` -> `"Animations"`
       - otherwise -> `"Ready"`
3. **`PreloadRules.formatImageAssetIds(numericIds: { number }): { string }`**:
   - Converts positive finite integers (`id > 0 and math.floor(id) == id`) into `"rbxassetid://" .. tostring(id)`, deduplicates preserving first-seen order via `collectUniqueAssetIds`, ignores non-numbers / `0` / negatives / `NaN` / `Inf` / non-integers, and never mutates input.

### 4.2 `src/ReplicatedStorage/Core/UiAssetPreloader.luau` (NEW)
Must be safe to `require` from both `ReplicatedFirst/LoadingScreen.client.luau` and `StarterPlayerScripts/Client/EquipmentHudController.client.luau` (no PlayerScripts dependency!).
- **Exported API**:
  ```luau
  UiAssetPreloader.PANEL_SKIN_KEYS = { "PanelModal", "PanelCard", "PanelInset" }
  function UiAssetPreloader.collectAllAssetIds(): { string }
  function UiAssetPreloader.collectPanelSkinAssetIds(): { string }
  function UiAssetPreloader.isLoaded(): boolean
  function UiAssetPreloader.isPanelSkinsLoaded(): boolean
  function UiAssetPreloader.preloadAllAsync(
      onProgress: ((done: number, total: number) -> ())?,
      timeoutSec: number?,
      batchSize: number?
  ): (number, number)
  function UiAssetPreloader.ensurePanelSkinsLoaded(timeoutSec: number?): boolean
  ```
- **Asset Sources** (each required defensively via `pcall` in case an atlas helper is missing):
  1. `UiSkinAssets.getAssetIds()` (all 15 9-Slice skins: `PanelModal`, `PanelCard`, `PanelInset`, `Btn*`, `Slot*`)
  2. `HudIconUtil.getAtlasAssetIds()`
  3. `EquipIconUtil.getAtlasAssetIds()`
  4. `ItemIconUtil.getAtlasAssetIds()`
  5. `MonsterIconUtil.getAtlasAssetIds()`
  - Format and deduplicate through `PreloadRules.formatImageAssetIds(...)`.
  - Keep **panel skin IDs (`PanelModal`, `PanelCard`, `PanelInset`) first in the list** so even if a slow client hits timeout mid-preload, the modal/card/inset background frames are preloaded first!
- **Preloading Mechanism**:
  - Cache transient `ImageLabel` instances per `assetId` (`local templates: { [string]: ImageLabel } = {}`, unparented or under a hidden cache table; `image.Image = assetId`).
  - Batch via `PreloadRules.chunkIds(uniqueIds, batchSize)` and run `ContentProvider:PreloadAsync(batch)` inside a `task.spawn` + `PreloadRules.isTimedOut` wait loop (exact same fail-open pattern as `SoundPreloader.luau`!).
  - Mark `panelSkinsLoaded = true` as soon as the panel-skin batch completes (or immediately if `collectPanelSkinAssetIds()` is empty).
  - Mark `allLoaded = true` when all batches complete without timeout.
  - `ensurePanelSkinsLoaded(timeoutSec?)`: if `panelSkinsLoaded` is already `true`, return `true` immediately (0 yield!); otherwise preload only `collectPanelSkinAssetIds()` with `timeout = timeoutSec or 1.5`, set `panelSkinsLoaded = true`, and return whether it completed before timeout (always fail-open so UI never deadlocks).

### 4.3 `src/ReplicatedFirst/LoadingScreen.client.luau`
- Require `UiAssetPreloader` from `ReplicatedStorage.Core` alongside `SoundPreloader`.
- Track `uiDone = 0`, `uiTotal = 0`.
- Before starting preloads, initialize `uiTotal` (or update inside `onProgress` callback); pass `(audioDone, audioTotal, animDone, animTotal, uiDone, uiTotal)` into `PreloadRules.computeProgress(...)`.
- In `applyProgress()`: handle `elseif snapshot.stage == "Ui" then` using `LocalizationKeys.Loading_Stage_Ui` with fallback `"Loading UI assets ({done}/{total})..."`.
- Execution order:
  1. `SoundPreloader.preloadAllAsync(...)`
  2. `UiAssetPreloader.preloadAllAsync(...)` (if `not isTimedOut()`)
  3. `preloadAnimations(...)` (if `shouldPreloadAnims and not isTimedOut()`)
- Before fading out and setting `ClientAssetsLoaded = true`, clamp `uiDone = math.max(uiDone, uiTotal)` alongside `audioDone` and `animDone`.

### 4.4 `EquipmentHudController.client.luau` — Skills Frame Preload Gate
- Require `UiAssetPreloader` from `ReplicatedStorage.Core`.
- Track `local skillOpenSeq = 0`.
- Add helper `local function runWhenPanelSkinsReady(callback: () -> ())`:
  - Increment `skillOpenSeq += 1`; capture `local seq = skillOpenSeq`.
  - If `UiAssetPreloader.isPanelSkinsLoaded()` is already `true` (normal case after `LoadingScreen`), invoke `callback()` synchronously with zero delay!
  - Otherwise `task.spawn` -> `UiAssetPreloader.ensurePanelSkinsLoaded(1.5)` -> if `seq == skillOpenSeq` (no newer close/tab-switch superseded it), invoke `callback()`.
- Call `runWhenPanelSkinsReady(...)` in `openMenu(tab)` when `tab == "Skills"` and in `selectTab(tab)` when `tab == "Skills"`.
- In `setModalOpen(false)` / `hideForOtherOwner()` / closing the modal, increment `skillOpenSeq += 1` so an in-flight preload callback never re-opens a closed modal!

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/PreloadRules.spec.luau` passes all existing 2-stage tests unchanged AND new tests covering:
  - 3-stage weighted progress (`Audio 45%`, `Ui 30%`, `Animations 25%`) and stage transitions (`Audio -> Ui -> Animations -> Ready`).
  - Zero-total redistribution (e.g., `audioTotal = 0, uiTotal = 10, animTotal = 0` gives 100% weight to `Ui`).
  - `formatImageAssetIds` deduplication, order preservation, and filtering of `0`, negative, float, `NaN`, `Inf`.
- [x] `UiAssetPreloader.luau` preloads `UiSkinAssets` + all 4 atlas utilities and puts `PanelModal`/`PanelCard`/`PanelInset` first.
- [x] `EquipmentHudController.client.luau` cancels pending async `Skills` open if the user closes/switches tabs before preload finishes, and remains under Luau's 200 local-register limit.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content-check + all `lune` tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/PreloadRules.luau`.

## 7. Implementation Note
- Omitting `uiDone` and `uiTotal` keeps the old Audio 70% / Animations 30% progress. Passing either argument switches to Audio 45% / UI 30% / Animations 25%, and a category with total `0` drops its weight.
- `UiAssetPreloader` preloads `PanelModal`, `PanelCard`, and `PanelInset` before the other skins and atlas pages. `ensurePanelSkinsLoaded(1.5)` returns immediately when those panels are already loaded, and still opens the gate if the wait times out.
- `LoadingScreen` runs sound, then UI, then animations, and shows `LocalizationKeys.Loading_Stage_Ui`.
- Opening or switching to Skills waits on that gate. Closing the modal, another full-safe owner taking over, or switching to Gear/Craft bumps `skillOpenSeq` so a late callback cannot reopen Skills.
- `verify.ps1`: `PASS 677/677 (78 files)`. `luau.compile` succeeded for `LoadingScreen.client.luau`, `EquipmentHudController.client.luau`, and `UiAssetPreloader.luau`. Excel, `WildHunter.csv`, and `LocalizationKeys` were not changed. Studio play was not run.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-118.md and implement strictly within its Scope & Files and Data Contracts.
Summary of changes:
1) `PreloadRules.luau` + `tests/unit/PreloadRules.spec.luau`: extend `PreloadStage` with `"Ui"`, add backward-compatible optional `uiDone`/`uiTotal` 3-category weighting (`0.45 / 0.30 / 0.25`) to `computeProgress`, and add `formatImageAssetIds`.
2) Create `src/ReplicatedStorage/Core/UiAssetPreloader.luau` to batch-preload `UiSkinAssets` (with `PanelModal`/`PanelCard`/`PanelInset` prioritized first) plus `HudIconUtil`/`EquipIconUtil`/`ItemIconUtil`/`MonsterIconUtil` atlas pages, exposing `isPanelSkinsLoaded()` and fail-open `ensurePanelSkinsLoaded(1.5)`.
3) `LoadingScreen.client.luau`: run `UiAssetPreloader.preloadAllAsync` during first-entry loading using pre-synced `LocalizationKeys.Loading_Stage_Ui`.
4) `EquipmentHudController.client.luau`: gate opening/switching to the `Skills` tab on `UiAssetPreloader.ensurePanelSkinsLoaded(1.5)` (synchronous 0-delay when already preloaded; guarded by sequence token against close/tab races).
Do NOT modify IdleHudController, DiabloHudBar, CombatController, LobbySignboardController, SkillTreeView, boss/dungeon files, Excel sheets, or WildHunter.csv.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, confirm client scripts stay under 200 locals, and report changed files and test summary concisely.
```
