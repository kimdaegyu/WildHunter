# TASK-086: Upright Dummy Hit-Spin, Signboard Font Size Restore & ConstDataSheet Dummy Sign Height

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Eliminate torso/head tilting in Training Dummy hit reaction stage 3 so all 3 hit animations spin strictly upright, restore readable previous signboard font sizes broken by `TextWrapped = false` disabling `TextScaled`, and raise `DummyUpgradeSign` higher above the Training Dummy using a new `LobbyDummySignHeightY` constant in `ConstDataSheet.xlsx`.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx`
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.txt` *(regenerated via `scripts/sync-content.ps1 -TablesOnly`)*
- `src/ReplicatedStorage/Shared/Rules/DummyReactionRules.luau`
- `src/ReplicatedStorage/Shared/Rules/LobbyLayoutRules.luau`
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/LobbySignboardController.client.luau`
- `tests/unit/DummyReactionRules.spec.luau`
- `tests/unit/LobbyLayoutRules.spec.luau`

### Out of Scope (Do NOT touch)
- `src/localization/WildHunter.csv`, `LocalizationKeys.luau`, or any localization keys.
- `CombatRuntimeAdapter.luau`, `IdleLoopAdapter.luau`, `PenWorldController.client.luau`, `DummyAutoTrainRules.luau`.
- DataStore schema, combat damage formulas, or dungeon systems.

## 3. Reference (Optional — KDS Reuse)
- Follow existing `LobbyOwnerAvatarHeightY` pattern in `ConstDataSheet.xlsx` + `LobbyWhiteboxAdapter.luau` (`readConstOptional`).
- Match pre-TASK-085 `makeSurfaceSignboard` / `makeVisitorSign` sizing from commit `43dd88d`.

## 4. Specification & Data Contracts

### 4.1 Upright-Only Training Dummy Hit-Spin (`DummyReactionRules.luau` + `LobbySignboardController.client.luau`)
**Root Cause**: Stage 3 of `DummyReactionRules.samplePose` applied negative pitch (`lowerTorso.pitch = -8 * envelope`, `upperTorso.pitch = -35 * envelope`, `head.pitch = -22 * envelope`), leaning the dummy backwards by `-43°`+ on every 3rd hit. Stage 2 also applied `head.pitch = 8 * lagged`, and the static-mesh fallback in `applyDummyPose` rotated around `upperTorso.pitch`.

1. **Strict Upright Invariant (`DummyReactionRules.luau`)**:
   - Across **all 3 stages (`1`, `2`, `3`)** and **all elapsed times**, `lowerTorso`, `upperTorso`, and `head` MUST have **`pitch == 0` and `roll == 0`** (pure Y-axis `yaw` spin only — the dummy never leans or tilts).
   - Stage 1: Keep upright clockwise spin (`lowerTorso = euler(0, yaw, 0)`, `upperTorso = euler(0, yaw, 0)`, `head = euler(0, yaw * 0.35, 0)`, arms flare).
   - Stage 2: Keep upright counter-clockwise spin (`lowerTorso = euler(0, yaw, 0)`, `upperTorso = euler(0, yaw, 0)`), and remove head pitch:
     ```luau
     head = euler(0, -SPIN_YAW_DEG * lagged * 0.55, 0),
     ```
   - Stage 3: Replace backward-leaning stagger with an energetic upright double-twist + arm-fling:
     ```luau
     local envelope = spinEnvelope(t, STAGGER_PEAK_FRACTION, 5.5)
     local throwPitch = -ARM_THROW_PITCH_DEG * envelope
     return {
     	lowerTorso = euler(0, 180 * envelope, 0),
     	upperTorso = euler(0, SPIN_YAW_DEG * envelope, 0),
     	head = euler(0, 120 * envelope, 0),
     	leftUpperArm = euler(throwPitch, 0, 28 * envelope),
     	rightUpperArm = euler(throwPitch, 0, -28 * envelope),
     }
     ```
   - Remove unused local `STAGGER_PITCH_DEG` so `selene` reports zero unused-variable warnings. Keep exported `DummyReactionRules.STAGGER_PEAK_FRACTION` unchanged.
2. **Static-Mesh Fallback (`LobbySignboardController.client.luau`)**:
   - In `applyDummyPose`, when `cache.matched == 0 and animTarget.Name == "DummyPrefabVisual"`, spin strictly around Y (zero pitch/roll):
     ```luau
     animTarget:PivotTo(cache.basePivot * CFrame.Angles(0, math.rad(pose.upperTorso.yaw), 0))
     ```

### 4.2 Restore Previous Readable Signboard Font Size (`LobbySignboardController.client.luau`)
**Root Cause**: In Roblox, setting `TextWrapped = false` **after** `TextScaled = true` silently resets `TextScaled` back to `false` (engine coupling). Because `TextSize` was not set, all signboard labels/buttons rendered at Roblox's tiny default `TextSize = 14` on a `560×320` canvas.

1. **Remove `TextWrapped = false` and `TextTruncate = Enum.TextTruncate.AtEnd`** from all `TextLabel` and `TextButton` elements inside both `makeSurfaceSignboard` and `makeVisitorSign` so `TextScaled = true` + `UITextSizeConstraint` works properly.
2. **Restore exact previous `480×300` `SurfaceGui` sizing** (applies to both `PenUpgradeSign` and `DummyUpgradeSign` so both look identical and bold):
   - **`makeSurfaceSignboard`**:
     - `gui.CanvasSize = Vector2.new(480, 300)`
     - `UIPadding`: Top `20`, Bottom `20`, Left `24`, Right `24`
     - `UIListLayout`: `Padding = UDim.new(0, 12)`
     - `Title`: `Size = UDim2.new(1, 0, 0, 52)`, `TextSize = 44`, `TextScaled = true`, `UITextSizeConstraint { MaxTextSize = 44, MinTextSize = 14 }`
     - `LevelLabel`: `Size = UDim2.new(1, 0, 0, 46)`, `TextSize = 38`, `TextScaled = true`, `UITextSizeConstraint { MaxTextSize = 38, MinTextSize = 12 }`
     - `UpgradeButton`: `Size = UDim2.new(1, 0, 0, 80)`, `TextSize = 36`, `TextScaled = true`, `UITextSizeConstraint { MaxTextSize = 36, MinTextSize = 12 }`
   - **`makeVisitorSign`**:
     - `gui.CanvasSize = Vector2.new(480, 300)`
     - `UIPadding`: Top `28`, Bottom `28`, Left `24`, Right `24`
     - `UIListLayout`: `Padding = UDim.new(0, 16)`
     - `Title`: `Size = UDim2.new(1, 0, 0, 64)`, `TextSize = 44`, `TextScaled = true`, `UITextSizeConstraint { MaxTextSize = 44, MinTextSize = 16 }`
     - `LevelLabel`: `Size = UDim2.new(1, 0, 0, 52)`, `TextSize = 38`, `TextScaled = true`, `UITextSizeConstraint { MaxTextSize = 38, MinTextSize = 14 }`

### 4.3 Higher `DummyUpgradeSign` Height via `ConstDataSheet.xlsx` (`ConstDataSheet.xlsx` + `LobbyLayoutRules.luau` + `LobbyWhiteboxAdapter.luau`)
1. **`ConstDataSheet.xlsx` Row**:
   - Append a new row to `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` (sheet 1, columns `Key, Value, Type, Desc`):
     - `Key`: `LobbyDummySignHeightY`
     - `Value`: `12.5`
     - `Type`: `number`
     - `Desc`: `Center height in studs of DummyUpgradeSign above PlotGround (board height 4.0 -> bottom at Y=10.5)`
   - Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` to regenerate `src/ReplicatedStorage/Shared/Table/ConstDataSheet.txt`.
   - Note: `Y = 12.5` places the `4.0`-stud board bottom at `Y = 10.5` — cleanly above the `5.2`-stud dummy head, above rising mastery popups (`~7.5`), and above the `8.8`-stud Tier 5 fence while staying comfortably in camera view.
2. **Pure Resolver (`LobbyLayoutRules.luau`)**:
   ```luau
   LobbyLayoutRules.DEFAULT_DUMMY_SIGN_HEIGHT_Y = 12.5

   function LobbyLayoutRules.resolveDummySignHeightY(value: number?): number
   ```
   - Returns `LobbyLayoutRules.DEFAULT_DUMMY_SIGN_HEIGHT_Y` (`12.5`) when `value == nil`, `NaN`, `±math.huge`, or `value <= 0`.
   - Otherwise returns `value`.
3. **Server Adapter Wiring (`LobbyWhiteboxAdapter.luau`)**:
   - In `LobbyWhiteboxAdapter.init()`:
     ```luau
     local dummySignHeightY = LobbyLayoutRules.resolveDummySignHeightY(
     	readConstOptional(rows, "LobbyDummySignHeightY", LobbyLayoutRules.DEFAULT_DUMMY_SIGN_HEIGHT_Y)
     )
     ```
   - Pass `dummySignHeightY: number` into `buildWhiteboxTemplate(...)` and `placePlot(...)`.
   - In `buildWhiteboxTemplate`: set `DummyUpgradeSign` `cframe = CFrame.new(lateral, dummySignHeightY, -config.dummyOffset)`.
   - In `placePlot` (before `clone:PivotTo(...)`):
     - If `existingDummySign` is missing, create it at `CFrame.new(lateral, dummySignHeightY, -config.dummyOffset)`.
     - If `existingDummySign` already exists (e.g. from a saved `ServerStorage.Prefabs.PlayerPlotTemplate`), update its local Y to `dummySignHeightY` while preserving its X, Z, and rotation:
       ```luau
       local pos = existingDummySign.Position
       existingDummySign.CFrame = CFrame.new(pos.X, dummySignHeightY, pos.Z)
       	* (existingDummySign.CFrame - existingDummySign.CFrame.Position)
       ```
   - Keep `alignPlotToTerrain` shifting `DummyUpgradeSign` by `deltaY` so terrain clearance stays exact.

### 4.4 Edge Cases
1. `DummyReactionRules.step` with `NaN`, `±math.huge`, or negative `dt` stays finite and returns upright poses (`pitch == 0`, `roll == 0` on torso/head).
2. `LobbyLayoutRules.resolveDummySignHeightY` with `nil`, `0`, `-5`, `0 / 0`, `math.huge`, `-math.huge` safely falls back to `12.5`.
3. `ConstDataSheet.txt` parses `LobbyDummySignHeightY` as finite positive number (`12.5`).
4. Both `PenUpgradeSign` and `DummyUpgradeSign` (owner + visitor) share the restored `480×300` `SurfaceGui` without `TextWrapped = false`.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/DummyReactionRules.spec.luau` verifies across all 3 stages (multiple sample fractions `0.1..0.9` + peak) that `lowerTorso`, `upperTorso`, and `head` always have `pitch == 0` and `roll == 0`, while stage 3 still spins (`lowerTorso.yaw == 180`, `upperTorso.yaw == 360`, arms fling `pitch < -60`) and settles to zero pose.
- [x] `tests/unit/LobbyLayoutRules.spec.luau` verifies `LobbyLayoutRules.resolveDummySignHeightY` (valid positive values + `nil`/zero/negative/`NaN`/`Inf` fallback to `12.5`) and confirms `ConstDataSheet.txt` contains `LobbyDummySignHeightY` resolving to `12.5`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly` exits 0 and `ConstDataSheet.txt` matches `ConstDataSheet.xlsx`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + Excel/Localization checks + `lune`).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 7. Result
`verify.ps1` PASS 585/585 (74 files). All three hit-spin stages keep torso and head `pitch`/`roll` at 0; stage 3 peaks at yaw 180/360 with arm pitch below -60. Owner and visitor signboards are back to `480×300` with `TextScaled` and the previous text sizes. `LobbyDummySignHeightY=12.5` places `DummyUpgradeSign`, including a saved plot template. Localization stays `382` keys. DataStore schema is unchanged.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-086.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
After editing ConstDataSheet.xlsx, run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -TablesOnly`.
Then run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, and report changed files and test summary concisely.
```
