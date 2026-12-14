# TASK-042: First-Entry Loading Screen & Full SFX/Animation Preload Cache

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(pure preload rules, explicit config slots for future loading images, SoundManager template cache preload API, and responsive ReplicatedFirst loading screen are all explicitly specified below)*
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE
- **Pillar**: Infra / BossAction / HackAndSlash (Phase 4.6 Polish — Playtest Video Fix #2)

## 1. Goal (1-2 sentences)
Add a first-entry loading screen (`ReplicatedFirst`) that preloads all enabled SFX/BGM cues (into a resident `SoundService.WildHunterPreloadCache` template cache so playback never suffers first-play streaming lag) and registered combat animations before entering the game, with plug-and-play image slots (`LoadingScreenConfig`) for future artwork and a hard timeout guard so players can never get stuck.

## 2. Scope & Files
### Create — Pure Logic & Config (`--!strict`, ZERO Roblox globals)
- `src/ReplicatedStorage/Shared/Rules/PreloadRules.luau`
  - Pure deduplication, weighted progress math (70% Audio / 30% Animations), timeout check, and fade-out alpha helpers (exact signatures in Section 4.1).
- `src/ReplicatedStorage/Shared/Config/LoadingScreenConfig.luau`
  - Centralized config table with empty placeholder slots (`BACKGROUND_IMAGE_ID = ""`, `LOGO_IMAGE_ID = ""`) ready for future artwork drop-in, plus timing/batch constants.
- `tests/unit/PreloadRules.spec.luau`
  - Full unit test suite for `PreloadRules` and `LoadingScreenConfig`.

### Create — Shared Preloader & First-Entry Loading Screen
- `src/ReplicatedStorage/Core/SoundPreloader.luau`
  - Shared client audio preload cache (`SoundService.WildHunterPreloadCache`) used by both `ReplicatedFirst/LoadingScreen.client.luau` and `SoundManager.luau` so `ReplicatedFirst` never races `PlayerScripts`.
- `src/ReplicatedFirst/LoadingScreen.client.luau`
  - Removes Roblox's default loading screen (`ReplicatedFirst:RemoveDefaultLoadingScreen()`), sets `LocalPlayer:SetAttribute("ClientAssetsLoaded", false)` immediately, shows a fullscreen dark backdrop + `ResponsiveCanvas`-compatible centered progress panel (with optional `BackgroundImage` / `LogoImage` driven by `LoadingScreenConfig`), waits for `game:IsLoaded()`, preloads SFX via `SoundManager.preloadAllAsync` and valid `Animation` assets under `ReplicatedStorage/Animations`, enforces `minDisplaySec` + `timeoutSec`, sets `LocalPlayer:SetAttribute("ClientAssetsLoaded", true)`, and fades out smoothly over `fadeOutSec` before destroying itself.

### Modify — Project Mapping, Audio Cache & Entry Gates
- `default.project.json`
  - Add `"ReplicatedFirst": { "$className": "ReplicatedFirst", "$path": "src/ReplicatedFirst" }` under `"tree"`.
- `scripts/verify.ps1`
  - Add `"src/ReplicatedFirst"` to both `$luauTargets` and `$lintTargets` so StyLua and Selene cover the loading screen automatically.
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/SoundManager.luau`
  - Add `SoundManager.preloadAllAsync(onProgress: ((done: number, total: number) -> ())?, timeoutSec: number?): (number, number)` and `SoundManager.isPreloaded(): boolean`.
  - Maintain a resident template folder `SoundService.WildHunterPreloadCache` storing one preloaded `Sound` instance per unique enabled `AssetId` from `SoundDataSheet` (`preloadedTemplates: { [string]: Sound }`).
  - Preload template `Sound`s in batches via `ContentProvider:PreloadAsync(batch, callback)` with a hard wall-clock deadline (`timeoutSec or 12`) so broken/slow CDN entries never hang startup.
  - In `SoundManager.playCue(...)`: when `preloadedTemplates[playable.AssetId]` exists, clone the preloaded template (`template:Clone()`, resetting `TimePosition = 0`, `Volume = 0`, `Looped = playable.Looped`) instead of cold-creating `Instance.new("Sound")`; keep `Instance.new("Sound")` as safe fallback when not yet preloaded.
  - Note: `SoundManager.cleanup()` should NOT destroy `WildHunterPreloadCache` (or if cleared, clear `preloadedTemplates` and `preloadedFlag` cleanly so reload/respawn stays consistent).
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau`
  - Gate initial `syncBgm` so while `player:GetAttribute("ClientAssetsLoaded") == false`, BGM playback waits and automatically starts as soon as `ClientAssetsLoaded` changes to `true` (if the attribute is `nil`, preserve immediate playback for Studio/legacy compatibility).
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
  - Gate player combat inputs (`beginAttack`, `submit`, `submitDodge`) to early-return while `player:GetAttribute("ClientAssetsLoaded") == false` so players cannot trigger swings or dodges behind the loading overlay.

### Out of Scope (Do NOT touch)
- Any `.xlsx`, `.txt`, or `.csv` files (`WildHunter.csv` and `LocalizationKeys.luau` already contain the `Loading_*` keys).
- `CombatFeelRules.luau` or `TASK-041` SFX timing/marker logic.
- `ServerScriptService` or `ServerStorage` files.

## 3. Reference (Optional — KDS Reuse)
- Follow `src/ReplicatedStorage/Core/ResponsiveCanvas.luau` (`1920x1080` virtual scaling) and `src/ReplicatedStorage/Shared/Config/UIThemeTokens.luau` for Style-1 visual consistency.

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Rules/PreloadRules.luau`
```luau
export type PreloadStage = "Init" | "Audio" | "Animations" | "Ready"

export type ProgressSnapshot = {
	ratio: number, -- clamped [0, 1]
	percent: number, -- integer [0, 100]
	stage: PreloadStage,
}

local PreloadRules = {
	DEFAULT_TIMEOUT_SEC = 12,
	DEFAULT_BATCH_SIZE = 6,
	AUDIO_WEIGHT = 0.70,
	ANIMATION_WEIGHT = 0.30,
}

-- Deduplicates and trims asset id strings, discarding non-strings, empty strings, and "0".
-- Preserves first-seen order. Never mutates input.
function PreloadRules.collectUniqueAssetIds(ids: { string }): { string }

-- Splits a list into contiguous batches of size batchSize (clamped integer >= 1, default DEFAULT_BATCH_SIZE).
-- Returns an empty array for empty input. Never mutates input.
function PreloadRules.chunkIds(ids: { string }, batchSize: number?): { { string } }

-- Computes weighted progress across Audio (70%) and Animations (30%).
-- Rules:
--   * If both audioTotal <= 0 and animTotal <= 0 -> ratio = 1, percent = 100, stage = "Ready".
--   * If one category has total <= 0, the other category receives 100% of the weight.
--   * Non-finite or negative done/total values are treated as 0; done is clamped to [0, total].
--   * Stage selection:
--       - ratio >= 1 -> "Ready"
--       - audioTotal > 0 and audioDone < audioTotal -> "Audio"
--       - animTotal > 0 and animDone < animTotal -> "Animations"
--       - otherwise -> "Ready"
--   * percent = math.clamp(math.floor(ratio * 100 + 0.5), 0, 100).
function PreloadRules.computeProgress(
	audioDone: number,
	audioTotal: number,
	animDone: number,
	animTotal: number
): ProgressSnapshot

-- Returns true if elapsedSec is finite and >= effectiveMaxSec (default DEFAULT_TIMEOUT_SEC).
-- Non-finite elapsedSec or effectiveMaxSec <= 0 returns true (fail-open so loading never hangs).
function PreloadRules.isTimedOut(elapsedSec: number, maxSec: number?): boolean

-- Computes fade-out visibility alpha in [0, 1] (1 = fully opaque at elapsed == 0, 0 = fully hidden at elapsed >= duration).
-- Non-finite or durationSec <= 0 returns 0 immediately.
function PreloadRules.computeFadeAlpha(elapsedSec: number, durationSec: number): number
```

### 4.2 `src/ReplicatedStorage/Shared/Config/LoadingScreenConfig.luau`
```luau
--!strict
-- Drop-in image slots and timing settings for the first-entry Loading Screen.
-- Set BACKGROUND_IMAGE_ID / LOGO_IMAGE_ID to "rbxassetid://<id>" once artwork is uploaded.

local LoadingScreenConfig = {
	BACKGROUND_IMAGE_ID = "", -- Fullscreen loading art (optional; dark gradient fallback when empty)
	LOGO_IMAGE_ID = "", -- Top-center game title logo (optional; styled text title fallback when empty)
	PRELOAD_ANIMATIONS = true, -- Also preload valid Animation clips under ReplicatedStorage/Animations
	TIMEOUT_SEC = 12, -- Hard upper bound so slow/failed CDN assets never trap the player
	MIN_DISPLAY_SEC = 0.6, -- Prevents single-frame flicker when assets are already cached locally
	FADE_OUT_SEC = 0.4, -- Smooth transition into the 1F Lobby
	BATCH_SIZE = 6, -- Assets per ContentProvider:PreloadAsync batch for live progress bar updates
	DISPLAY_ORDER = 1000, -- Renders above all HUD ScreenGuis
}

return LoadingScreenConfig
```

### 4.3 `SoundManager.preloadAllAsync` Contract
- Collects all rows from `ensureCatalog().orderedRows` where `row.Enabled == true` and `row.AssetId ~= ""`.
- Deduplicates `AssetId`s via `PreloadRules.collectUniqueAssetIds(...)`.
- Creates (or reuses) `Folder` `"WildHunterPreloadCache"` under `SoundService`.
- For each unique `assetId`, creates a template `Sound` (`Name = "Preload_" .. index`, `SoundId = assetId`, `Volume = 0`, `Parent = cacheFolder`) and stores `preloadedTemplates[assetId] = sound`.
- Runs `ContentProvider:PreloadAsync(batch)` in chunks (`PreloadRules.chunkIds(..., batchSize)`), wrapped in `pcall`, checking `PreloadRules.isTimedOut(os.clock() - startedAt, timeoutSec)` before each batch so startup can NEVER deadlock.
- Invokes `onProgress(done, total)` after each asset/batch completes.
- Sets `preloaded = true` on completion or timeout and returns `(done, total)`.
- Note: if `PreloadAsync` is called again after already preloaded, immediately reports `(total, total)` and returns without duplicating cache instances.

### 4.4 `src/ReplicatedFirst/LoadingScreen.client.luau` UI & Lifecycle Rules
1. **Immediate Boot (Before `ReplicatedStorage` finishes replicating)**:
   - Run `pcall(function() ReplicatedFirst:RemoveDefaultLoadingScreen() end)`.
   - Immediately set `localPlayer:SetAttribute("ClientAssetsLoaded", false)`.
   - Create a fullscreen `ScreenGui` (`Name = "WildHunterLoadingScreen"`, `DisplayOrder = 1000`, `ResetOnSpawn = false`, `IgnoreGuiInset = true`, `ScreenInsets = Enum.ScreenInsets.None`, `ZIndexBehavior = Enum.ZIndexBehavior.Sibling`) under `PlayerGui` with a full-bleed dark gradient backdrop (`#0B1020` → `#162038`) and an `ImageLabel` (`Name = "BackgroundImage"`, `ScaleType = Enum.ScaleType.Crop`, `Visible = false` until `LoadingScreenConfig.BACKGROUND_IMAGE_ID ~= ""`).
   - Inside a safe-inset inner container scaled proportionally via `UIScale` (`ResponsiveUiRules.computeCanvas` once replicated, or clean `Scale`-based centered container `Size = UDim2.fromScale(0.72, 0.36)` with `UISizeConstraint` `MaxSize = Vector2.new(960, 360)` so it works identically on Mobile, Tablet, 1080p/4K PC, and Windowed mode even before `ReplicatedStorage` loads!).
   - Show:
     - Optional `LogoImage` (`ImageLabel`, `ScaleType = Enum.ScaleType.Fit`, shown only when `LOGO_IMAGE_ID ~= ""`), else bold `Title` label (`"HUNT & TAME: Wild Beasts"` fallback until `Localization` is ready).
     - `Subtitle` label, rounded progress bar track + bright gold/cyan fill bar, `ProgressPct` (`"0%"`..`"100%"`), and `StageLabel`.
2. **Async Loading Pipeline**:
   - Wait for `if not game:IsLoaded() then game.Loaded:Wait() end`.
   - `WaitForChild` with finite timeouts (`10s`) on `ReplicatedStorage` -> `Core` (`Localization`, `LocalizationKeys`), `Shared/Config/LoadingScreenConfig`, `Shared/Rules/PreloadRules`, `StarterPlayerScripts/Client/Systems/SoundManager` (Wait: in Roblox, `ReplicatedFirst` scripts should NOT depend on `StarterPlayerScripts` path because `StarterPlayerScripts` is cloned into `PlayerScripts`! Instead, let `LoadingScreen.client.luau` preload `SoundDataSheet` + `Animations` directly via `ContentProvider:PreloadAsync` into `SoundService.WildHunterPreloadCache` using `TableData` + `SoundTableLoader`, OR expose a shared `SoundPreloader` helper under `ReplicatedStorage/Core/SoundPreloader.luau` that BOTH `LoadingScreen.client.luau` and `SoundManager.luau` use! **Use `ReplicatedStorage/Core/SoundPreloader.luau`** — this avoids any fragile `PlayerScripts` wait race!).
   - **CRITICAL ARCHITECTURE CLARIFICATION (Use `ReplicatedStorage/Core/SoundPreloader.luau`)**:
     - Create `src/ReplicatedStorage/Core/SoundPreloader.luau` as the shared client cache owner (`SoundService.WildHunterPreloadCache`, `SoundPreloader.preloadAllAsync(onProgress, timeoutSec, batchSize)`, `SoundPreloader.getTemplate(assetId): Sound?`, `SoundPreloader.isPreloaded(): boolean`, `SoundPreloader.cleanup()`).
     - `LoadingScreen.client.luau` requires `ReplicatedStorage.Core.SoundPreloader`, calls `SoundPreloader.preloadAllAsync(...)`, then preloads valid `Animation` instances under `ReplicatedStorage:FindFirstChild("Animations")` in batches via `ContentProvider:PreloadAsync`.
     - `SoundManager.luau` delegates `SoundManager.preloadAllAsync` / `SoundManager.isPreloaded` to `SoundPreloader`, and inside `SoundManager.playCue` clones `SoundPreloader.getTemplate(playable.AssetId)` when present!
3. **Localization Keys (Already Synced in `LocalizationKeys.luau`)**:
   - `LocalizationKeys.Loading_Title`
   - `LocalizationKeys.Loading_Subtitle`
   - `LocalizationKeys.Loading_Stage_Init`
   - `LocalizationKeys.Loading_Stage_Audio` (`{done}`, `{total}`)
   - `LocalizationKeys.Loading_Stage_Animations` (`{done}`, `{total}`)
   - `LocalizationKeys.Loading_Stage_Ready`
   - `LocalizationKeys.Loading_ProgressPct` (`{pct}`)
4. **Completion & Fail-Open Safety**:
   - Wrap the entire loading pipeline in `pcall` + deadline check (`LoadingScreenConfig.TIMEOUT_SEC`) so even if any module is missing in a partial test place, `ClientAssetsLoaded` is **guaranteed** to become `true` and the loading overlay is **guaranteed** to fade out and destroy itself cleanly.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/PreloadRules.spec.luau` tests `collectUniqueAssetIds`, `chunkIds`, `computeProgress` (normal, 0-total, >total clamp, NaN/Inf, single-category weight redistribution), `isTimedOut`, `computeFadeAlpha`, and `LoadingScreenConfig` defaults.
- [ ] `default.project.json` maps `ReplicatedFirst` -> `src/ReplicatedFirst`, and `scripts/verify.ps1` formats/lints `src/ReplicatedFirst`.
- [ ] `SoundPreloader.luau` + `SoundManager.luau` cache preloaded `Sound` templates under `SoundService.WildHunterPreloadCache` and clone from cache in `playCue` with safe fallback.
- [ ] `LoadingScreen.client.luau` uses `LocalizationKeys.Loading_*`, `LoadingScreenConfig` image slots, respects `TIMEOUT_SEC` fail-open safety, and sets `ClientAssetsLoaded` to `false` -> `true`.
- [ ] `DungeonHudController` delays BGM until `ClientAssetsLoaded ~= false`, and `CombatController` blocks combat inputs while `ClientAssetsLoaded == false`.
- [ ] Zero Roblox engine globals inside `Shared/Rules/PreloadRules.luau` and `Shared/Config/LoadingScreenConfig.luau`.
- [ ] Targeted verifications exit `0` (note: pre-existing `DungeonTableLoader`/`BossClashSim` mismatches from manual boss-balance `.xlsx` edits are outside this ticket):
  - `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Preload`
  - `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Sound`
  - `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter CombatFeel`

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-042.md and implement strictly within its Scope & Files and Data Contracts (including ReplicatedStorage/Core/SoundPreloader.luau so ReplicatedFirst never races PlayerScripts).
Do NOT modify anything listed under Out of Scope (Excel/.txt/.csv files, CombatFeelRules.luau, or ServerScriptService files).
In CombatController.client.luau, add ONLY the minimal `ClientAssetsLoaded == false` input guard inside `beginAttack`, `submit`, and `submitDodge` (preserve all TASK-041 audioState changes).
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Preload`, `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Sound`, and `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter CombatFeel` until all exit 0 (ignore the pre-existing DungeonTableLoader/BossClashSim sheet mismatch outside this ticket), then report changed files and test summary concisely.
```
