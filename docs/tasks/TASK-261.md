# TASK-261: Training Dummy Overhaul — 120% Zone & VFX, Overhead Base EXP Badge, 1:1 Model Mapping (Lv.1..30), 1/10s 80% Popups & Floor Z-Fighting Fix

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High` *(well-scoped data-table, pure-Luau rules, UI, VFX, and adapter update with explicit contracts)*
- **Fallback Escalation**: Escalate directly to Antigravity (`Gemini Neon`) if `Grok 4.7 High` fails `scripts/verify.ps1` after 1 retry.
- **Status**: DONE (Dummy 14/14, full verification 1244/1244 across 125 files, exit 0)
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Upgrade the 1F Training Dummy system with a 120% training zone & orbit radius (keeping `45°/s`), 120% scaled + `Lv.16..30` extended tier ring VFX, an overhead `BillboardGui` base EXP/s badge (no icon, own + visitor plots), 1:1 dummy prefab mapping across `Lv.1..30`, `1/10s` floating EXP popups (text-only 80% shrink + 0.09s micro-pulse on bottom-left HUD), and vertical floor/ring/post separation to prevent structural Z-fighting.

## 2. Scope & Files
### Modify (Data Tables — edit `.xlsx`, then run `scripts/sync-content.ps1 -TablesOnly`; NEVER hand-edit `.txt`)
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` *(syncs `.txt`)*
- `src/ReplicatedStorage/Shared/Table/FacilityUpgradeDataSheet.xlsx` *(syncs `.txt`)*

### Modify (Pure Rules — 100% Pure Luau, `--!strict`, zero Roblox globals)
- `src/ReplicatedStorage/Shared/Rules/PenWorldRules.luau`
- `src/ReplicatedStorage/Shared/Rules/PrefabContractRules.luau`
- `src/ReplicatedStorage/Shared/Rules/CurrencyFeedbackRules.luau`
- `src/ReplicatedStorage/Shared/Rules/VfxContractRules.luau`
- `src/ReplicatedStorage/Shared/Rules/SignboardUiRules.luau`

### Modify (Thin Adapters / Client Controllers)
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/LobbySignboardController.client.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/Systems/VfxManager.luau`

### Modify (Unit Tests)
- `tests/unit/CurrencyFeedbackRules.spec.luau`
- `tests/unit/PenWorldRules.spec.luau`
- `tests/unit/PrefabContractRules.spec.luau`
- `tests/unit/VfxContractRules.spec.luau`
- `tests/unit/SignboardUiRules.spec.luau`

### Out of Scope (Do NOT touch)
- Do NOT edit `ServerStorage.Prefabs` or run Roblox Studio MCP (existing `Dummy_Lv1..15` Z-fighting prefab cleanup is `TASK-262`; new `Dummy_Lv16..30` 3D import is `TASK-263`).
- Do NOT edit `default.project.json`, `DataConfig.luau`, `PlayerStore.luau`, `IdleSessionDomain.luau`, `IdleLoopAdapter.luau`, `CombatController.client.luau`, or `docs/HANDOFF.md`.
- Do NOT change `PenFence` max visual tier (`MAX_PEN_VISUAL_TIER` MUST remain `15`).

## 3. Reference
- Existing Training Dummy specs & layout: `src/ReplicatedStorage/Shared/Rules/DummyAutoTrainRules.luau`, `src/ReplicatedStorage/Shared/Rules/LegoTerrainRules.luau`, `docs/UI_GUIDELINES.md`.
- Reference UI mockup: `SampleMovie/목각인형개선.png` (red circle = 120% zone, top blue box = base EXP/s badge above signboard, purple box = 1/10s floating EXP popup).

## 4. Specification & Data Contracts

### 4.1 Excel Data Tables (`scripts/sync-content.ps1 -TablesOnly` required)
1. **`ConstDataSheet.xlsx`**:
   - `DummyAutoRadiusStuds`: `6` -> **`7.2`** *(120%; ring diameter = `14.4` studs)*
   - `DummyAutoOrbitRadiusStuds`: `4.5` -> **`5.4`** *(120%)*
   - Keep `DummyAutoOrbitSpeedDegPerSec` = `45` *(explicit user decision: keep `45°/s`)*.
2. **`FacilityUpgradeDataSheet.xlsx`**:
   - For all `FacilityType == "Dummy"` rows (`Level` `1..30`), change `DummyPrefabName` from 2-levels-per-model (`Dummy_Lv1, Dummy_Lv1, ..., Dummy_Lv15, Dummy_Lv15`) to **1-level-per-model**: **`Dummy_Lv1` .. `Dummy_Lv30`**.
   - Keep all `UpgradeGoldCost`, `DummyMasteryPerHit`, and `DummyExpPerHit` values unchanged.

### 4.2 Pure Logic Contracts
1. **`PenWorldRules.luau`**:
   - Keep `PenWorldRules.MAX_PEN_VISUAL_TIER = 15` and `PenWorldRules.MAX_AUTHORED_VISUAL_TIER = 15` unchanged for PenFence callers.
   - Add **`PenWorldRules.MAX_DUMMY_VISUAL_TIER = 30`**.
   - In `requestedPrefabName` / `resolveTierWithFallback` / `resolveDummyTierWithFallback`:
     - When `dummy == true`: map `level` **1:1** (`math.clamp(visualLevel, 1, PenWorldRules.MAX_DUMMY_VISUAL_TIER)`) instead of `math.ceil(visualLevel / 2)`.
     - Clamp explicit `_LvN` suffix and fallback downward loop using `maxTier = if dummy then PenWorldRules.MAX_DUMMY_VISUAL_TIER else PenWorldRules.MAX_AUTHORED_VISUAL_TIER`.
2. **`PrefabContractRules.luau`**:
   - Expand `TrainingDummy` manifest generation from `1..15` to **`1..30`** (`TrainingDummy_Lv1` .. `TrainingDummy_Lv30`).
   - Update `PrefabContractRules.resolveDummyPrefabName(dummyLevel)` clamp from `1..15` to **`1..30`** (invalid / NaN / Inf / `<= 0` still fall back to `"TrainingDummy_Lv1"`).
3. **`SignboardUiRules.luau`**:
   - Add pure helper:
     ```luau
     function SignboardUiRules.computeBaseDummyExpPerSec(dummyExpPerHit: number?, tickSec: number?): number
     ```
     - Returns `0` for nil, non-finite, or `<= 0` `dummyExpPerHit`.
     - Uses `safeTick = if isFinitePositive(tickSec) then tickSec else 1`.
     - Returns `dummyExpPerHit / safeTick` (returns `0` if non-finite or `<= 0`).
4. **`CurrencyFeedbackRules.luau`**:
   - Update visual sub-tick cadence from `1/5s` to **`1/10s`**:
     - `CurrencyFeedbackRules.DUMMY_SUB_TICK_COUNT = 10`
     - `CurrencyFeedbackRules.DUMMY_VISUAL_TICK_SEC = 1 / 10`
   - Add fast micro-pulse constants for the bottom-left EXP HUD (Option B — completes inside `0.10s` without mid-tween stutter):
     - `CurrencyFeedbackRules.DUMMY_EXP_PUNCH_PEAK_SCALE = 1.12`
     - `CurrencyFeedbackRules.DUMMY_EXP_PUNCH_UP_SEC = 0.025`
     - `CurrencyFeedbackRules.DUMMY_EXP_PUNCH_DOWN_SEC = 0.065` *(total `0.09s < 0.10s`)*
   - Extend `computePunchScale` with optional `upSec: number?`, `downSec: number?` parameters (defaulting to `HUD_PUNCH_UP_SEC` and `HUD_PUNCH_DOWN_SEC` so existing callers and Gold punch remain 100% backward-compatible):
     ```luau
     function CurrencyFeedbackRules.computePunchScale(
         elapsedSec: number,
         peakScale: number?,
         upSec: number?,
         downSec: number?
     ): number
     ```
5. **`VfxContractRules.luau`**:
   - Update `resolveDummyTierRingSpec(dummyLevel, baseRingDiameterStuds?, reducedVfx?)`:
     - Still returns `nil` for `< 3` or non-finite.
     - Clamp `tier` to **`3..30`** (instead of `3..10`).
     - Default `baseDiameter = 14.4` (120% of 12).
     - `ringDiameterStuds = baseDiameter + 2.4` (120% of the previous `+2` margin).
     - **120% scale on vertical/size dimensions**: multiply legacy `riseHeightStuds` and `ringThicknessStuds` by `1.2`.
     - **Tier progression (`Lv.3..30`)**:
       - `Lv.3..10`: keep existing `DUMMY_TIER_PALETTE[3..10]` colors and step formula (`step = tier - 3`, `intensity = (tier - 2) / 8`), scaled by 1.2x on height/thickness.
       - `Lv.11..15`: share `Lv.10` palette & base intensity (`1.0`, 120% scaled) per user decision.
       - **`Lv.16..30` dedicated expansion**: add palette entries & escalating specs across `Lv.16..30` aligned with the `Lv.16..30` dummy themes:
         - `16..18` (Fire Dragon / Magma Golem / Astral Knight): crimson-orange → lava-amber → starlight-indigo (`intensity` `1.05..1.15`, `pillarCount = 8`, `hasDoubleRing = true`)
         - `19..22` (Beast Lion / Solar Paladin / Bamboo Panda / Oni Samurai): crimson-gold → radiant sun-gold → jade-emerald → scarlet-gold (`intensity` `1.18..1.26`, `pillarCount = 10`)
         - `23..26` (Kitsune / Coral Shark / Anubis / Emerald Beetle): sakura-magenta → ocean-cyan → pharaoh-gold → emerald-lime (`intensity` `1.28..1.35`, `pillarCount = 10`)
         - `27..30` (Clockwork Owl / Lunar Rabbit / Phoenix / Cosmic Lion): bronze-amber → lunar-violet → phoenix-flame → cosmic-rainbow gold+magenta (`intensity` `1.38..1.45`, `pillarCount = 12`)
       - `riseHeightStuds`, `particleCount`, `emitterPoints`, `ringThicknessStuds`, and `durationSec` increase smoothly through `Lv.30` (capped reasonably so mobile stays smooth, e.g. `emitterPoints <= 18`, `particleCount <= 60`, `riseHeightStuds <= 17.5`), and `reducedVfx == true` continues to halve/disable non-essential pillars & double-ring cleanly.

### 4.3 Server & Client Adapter Changes
1. **`LobbyWhiteboxAdapter.luau`**:
   - **Ring Size Sync**: When cloning `PlayerPlotTemplate` (around L1848), explicitly set:
     ```luau
     autoRing.Size = Vector3.new(0.04, autoRadius * 2, autoRadius * 2)
     autoRing.CFrame = CFrame.new(lateral, 0.055, -config.dummyOffset) * CFrame.Angles(0, 0, math.rad(90))
     ```
     and match the same thickness (`0.04`) and Y (`0.055`) in `buildWhiteboxTemplate` (around L1011).
   - **Structural Z-Fighting Vertical Separation**:
     - Pass `originY = 0.015` to `LegoTerrainRules.computeDummyDirtPadTiles(lateral, -dummyOffset, 0.015)` inside `ensureDummyDirtPad` so `DummyDirtPad` top (`Y = 0.015`) is cleanly above `PlotGround` top (`Y = 0.00`).
     - Place `DummyAutoRing` at `Y = 0.055` (thickness `0.04`, spanning `Y = 0.035 .. 0.075`).
     - In `seatDummyVisual`, seat the dummy bounding-box bottom at `mountFrame.Position + Vector3.new(0, 0.085, 0)` so `Post` (`Y >= 0.085`) never shares a coplanar face with `DummyDirtPad` (`0.015`) or intersects `DummyAutoRing` (`0.035..0.075`).
   - **1:1 Dummy Prefab Lookup (`1..30`)**:
     - In `resolveAvailableDummyPrefab(dummyLevel)`: replace `math.ceil(math.max(1, dummyLevel) / 2)` with `math.clamp(math.floor(math.max(1, dummyLevel)), 1, PenWorldRules.MAX_DUMMY_VISUAL_TIER)`. Keep downward fallback loop from `visualTier` to `1` checking `Dummy_LvN` then `TrainingDummy_LvN`.
     - In `publishDummyAssetCatalog`: loop `1 .. PenWorldRules.MAX_DUMMY_VISUAL_TIER` (`1..30`).
2. **`LobbySignboardController.client.luau`**:
   - **Overhead Base EXP/s `BillboardGui` (Own + Visitor Plots)**:
     - Build a pure lookup map `baseDummyExpPerHitByLevel: { [number]: number }` from `TableData.rows("FacilityUpgradeDataSheet")` where `row.FacilityType == "Dummy"`.
     - Create a reusable factory `makeBaseExpBillboard(name: string): (BillboardGui, TextLabel)`:
       - Stud-based `BillboardGui` (`Size = UDim2.fromScale(6.2, 1.35)`, `StudsOffsetWorldSpace = Vector3.new(0, 3.05, 0)`, `AlwaysOnTop = false`, `MaxDistance = 200`, `LightInfluence = 0`, `ResetOnSpawn = false`, `Enabled = false`).
       - Clean dark rounded badge (`Frame` + `UICorner` + `UIStroke` + subtle inner gloss) with a single centered **`TextLabel`** (**NO icon**) styled with `UITheme.applyGradientText(label, "Exp", 3.0)` + `UITextSizeConstraint(Min=12, Max=40)`.
       - Displays pure base rate only via `SignboardUiRules.computeBaseDummyExpPerSec(baseDummyExpPerHitByLevel[level], tickSec)` formatted with `Localization.getText(LocalizationKeys.Hud_HunterExpRate, nil, { amount = BigNumberRules.format(baseRate) })` (renders `"+1.39T/s"` in EN, `"+1.39T/초"` in KO).
     - Attach & sync this `BillboardGui` to `DummyUpgradeSign` for:
       1. Local player's own plot (`ownedPlot`, updating in `updateSignboards()` and `attachSignboards()`).
       2. Every occupied visitor plot (`visitorByPlot`, reading `plot:GetAttribute("DummyLevel")`, updating in `refreshVisitor()` and cleaning up in `destroyVisitor()` & `cleanup()`).
       - Hide (`Enabled = false`, `Adornee = nil`) whenever a plot is unoccupied or `baseRate <= 0`.
   - **1/10s Floating EXP Popups & 80% Text-Only Shrink**:
     - Expand popup pool from `16` to **`32`** (`for _ = 1, 32 do`).
     - Keep `BillboardGui.Size = UDim2.fromScale(5.0, 1.45)` and `ExpIcon.Size = UDim2.fromScale(0.26, 0.84)` **unchanged (100% icon size)**.
     - Shrink **ONLY the text label to 80%**:
       - `label.Size = UDim2.fromScale(if applied then 0.56 else 0.77, 0.80)`
       - `constraint.MaxTextSize = 29`, `constraint.MinTextSize = 13`
       - `UITheme.applyGradientText(label, "Exp", 2.6)` (80% stroke thickness `3.2 -> 2.6`).
   - **Stationary `Post` Guard for Single-Mesh Dummy Fallback**:
     - In `applyDummyPose`, when `cache.matched == 0 and animTarget.Name == "DummyPrefabVisual"`, if `animTarget` has a `BasePart` child named `"Post"`, cache its original `CFrame` in `DummyMotorCache` and restore `post.CFrame` after `animTarget:PivotTo(...)` (or only pivot non-`Post` parts) so `Post` stays anchored and motionless while the dummy body spins.
3. **`IdleHudController.client.luau`**:
   - Track active `expPunchUpSec` & `expPunchDownSec` (defaulting to `HUD_PUNCH_UP_SEC`, `HUD_PUNCH_DOWN_SEC`).
   - Update `triggerExpPunch(peak?, upSec?, downSec?)` and pass `(expPunchElapsed, expPunchPeak, expPunchUpSec, expPunchDownSec)` to `CurrencyFeedbackRules.computePunchScale`.
   - On `DummyExpVisualTickSerial`, trigger with **`(CurrencyFeedbackRules.DUMMY_EXP_PUNCH_PEAK_SCALE, CurrencyFeedbackRules.DUMMY_EXP_PUNCH_UP_SEC, CurrencyFeedbackRules.DUMMY_EXP_PUNCH_DOWN_SEC)`** (`1.12x`, `0.09s` total).
4. **`VfxManager.luau`**:
   - In `playDummyTierRingBurst`: scale `segCount` clamp up to `18` (`math.clamp(spec.emitterPoints, 6, 18)`), scale particle `Size` keypoints and `pillarWidth` by `1.2` so particles & energy pillars match the 120% expanded ring proportionally.

### 4.4 Edge Cases to Handle
- `baseDummyExpPerHitByLevel[dummyLevel]` missing or `dummyLevel` out of range (`0`, `NaN`, `999`): clamp/guard gracefully and hide badge if `<= 0`.
- `Dummy_Lv16..30` not yet uploaded in Studio: `resolveAvailableDummyPrefab` MUST cleanly fall back to the highest existing `Dummy_LvN` / `TrainingDummy_LvN` without erroring.
- Switching plots / player leaving / `cleanup()`: destroy all newly created `DummyBaseExpBillboard` instances (`owned` + `visitorByPlot`) with zero leaked connections or Gui instances.
- `reducedVfx == true`: popup thinning (`% 2 ~= 0`) and reduced tier ring VFX remain active and never exceed burst budgets.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `ConstDataSheet.xlsx` & `FacilityUpgradeDataSheet.xlsx` updated and synced via `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` (zero content-drift errors).
- [ ] Unit tests updated & passing for:
  - `CurrencyFeedbackRules` (`1/10s` cadence, `computeDummySubTickExp`, micro-pulse `0.09s / 1.12x` + default `0.20s / 1.24x` backward compatibility)
  - `PenWorldRules` (`MAX_PEN_VISUAL_TIER == 15`, `MAX_DUMMY_VISUAL_TIER == 30`, 1:1 dummy mapping + downward fallback)
  - `PrefabContractRules` (`TrainingDummy` count `30`, `resolveDummyPrefabName` `1..30` + invalid fallback)
  - `VfxContractRules` (`resolveDummyTierRingSpec` `Lv.3..30`, 120% scale, `Lv.16..30` distinct tiers, `reducedVfx`)
  - `SignboardUiRules` (`computeBaseDummyExpPerSec` happy path + invalid/zero/NaN guards)
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + content checks + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`** *(Cursor)*
```text
Read docs/tasks/TASK-261.md and implement strictly within its Scope & Files and Specification & Data Contracts.
Edit ConstDataSheet.xlsx and FacilityUpgradeDataSheet.xlsx (via Python openpyxl) and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` — NEVER hand-edit generated .txt files.
Do NOT modify anything listed under Out of Scope (do NOT touch Studio prefabs, default.project.json, IdleSessionDomain.luau, IdleLoopAdapter.luau, or docs/HANDOFF.md).
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter Dummy -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-261.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
