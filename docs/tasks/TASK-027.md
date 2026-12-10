# TASK-027: Pen World Upgrades — Level-Tiered Pen Prefabs, Autonomous Beast Roaming & 1s Gold Income Popups

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High` *(clear type contracts & isolated adapter/client scope — no complex combat physics or multi-actor race debugging)*
- **Status**: TODO
- **Pillar**: Idle (Phase 1-E of `docs/ROADMAP_V1.md`)

## 1. Goal (1-2 sentences)
Bring the 1F Lobby Pen to life by swapping Pen fence architecture across 5 visual tiers (`PenPrefabName` / `PenFence_Lv1..5` with whitebox fallbacks) as `penLevel` grows, letting deployed Pen beasts roam autonomously within the Pen bounds on the client with zero server-to-client per-frame replication overhead, and displaying pooled 1-second floating `+Gold` feedback above earning beasts.

## 2. Scope & Files
### Create
- `src/ReplicatedStorage/Shared/Rules/PenWorldRules.luau`
  - 100% pure Luau (`--!strict`, ZERO Roblox globals) for:
    1. Pen architectural tier & prefab name resolution (`resolvePenTier`).
    2. Pen roam bounding-box computation (`computeRoamBounds`, `clampToBounds`).
    3. Autonomous Wander agent state machine (`createWanderAgent`, `stepWanderAgent`).
    4. 1-second floating Gold income popup selection & `reducedVfx` aggregation (`selectGoldPopups`).
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau`
  - Watches `Workspace.WildHunterLobby` plots (`Plot_01..12`) and their `IdleDynamic` companions.
  - Drives client-side autonomous roaming (`PenWorldRules.stepWanderAgent`) with 12-player distance culling (`170` studs for non-owned plots).
  - Spawns pooled stud-scaled 3D `BillboardGui` `+Gold` popups every `1.0s` for the local player's owned Pen, respecting `ClientSettingsStore` (`showDamageText`, `reducedVfx`) and live `Localization`.
  - Plays `SoundManager.playCue("Upgrade")` when the local player's plot `PenVisualTier` increases.
- `tests/unit/PenWorldRules.spec.luau`
  - Pure Lune tests verifying tier/prefab resolution, roam bounds clamping, 500-step deterministic wander bounds/state safety, `NaN`/`Inf`/`dt <= 0` guards, `reducedVfx` gold popup aggregation, and `IdleSessionDomain.buildConfig` optional `PenPrefabName` parsing.

### Modify
- `src/ReplicatedStorage/Shared/Rules/PenIdleRules.luau`
  - Add optional `penPrefabName: string?` to `PenConfig.penLevels[level]` type definition (backward-compatible; no runtime breaking changes).
- `src/ServerScriptService/Server/Domain/IdleSessionDomain.luau`
  - In `buildConfig`, read optional `row.PenPrefabName` (trimmed, non-empty string -> stored as `penPrefabName`, otherwise `nil`) when building `penLevels`.
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`
  - Add `FenceMount` Attachment on `PlotGround` and group whitebox fence walls into a swappable child `Model` named `"FenceAssembly"` (keeping `PenUpgradeSign` and `OwnerSign` directly under the plot `Model` so `SurfaceGui` adornments never detach on swap!).
  - Export `LobbyWhiteboxAdapter.setPlotPenTier(slotIndex: number, penLevel: number, explicitPrefabName: string?)` supporting `ServerStorage.Prefabs.<prefabName>` Stage-2 drop-in and 5 distinct Stage-1 whitebox architectural tiers (`PenFence_Lv1`..`PenFence_Lv5`).
  - Reset unowned plots back to Lv1 (`setPlotPenTier(slotIndex, 1, nil)`) inside `setPlotOwner` when `userId == nil`.
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
  - Call `LobbyWhiteboxAdapter.setPlotPenTier(session.slotIndex, session.profile.penLevel, levelCfg and levelCfg.penPrefabName)` inside `refreshVisuals`.
  - Tag each spawned `Companion` BasePart in `IdleDynamic` with attributes: `CompanionUid` (`string`), `MonsterId` (`number`), `GradeId` (`number`), `GoldPerSec` (`number` via `PenIdleRules.getMonsterGoldPerSec(monster, config.pen, session.profile.penLevel)`), and `BaseHeight` (`1.5`).
- `src/localization/WildHunter.csv`
  - Add EN + KO key `Pen.Popup.GoldTick` (`+{amount}G` / `+{amount}G`), then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` to regenerate `WildHunter.rojo.csv` and `LocalizationKeys.luau`.

### Out of Scope (Do NOT touch)
- `DataConfig.luau`, `CageCarryRules.luau`, `DismantleRules.luau`, `DummyAutoTrainRules.luau`, `ResponsiveUiRules.luau`, `SignboardUiRules.luau`.
- `DungeonRuntimeAdapter.luau`, `CombatRuntimeAdapter.luau`, `EquipmentRuntimeAdapter.luau`.
- `IdleHudController.client.luau`, `LobbySignboardController.client.luau`, `DungeonHudController.client.luau`, `CombatController.client.luau`, `PenRosterController.client.luau`.
- Excel `.xlsx` files (official Zone 1 `FacilityUpgradeDataSheet.xlsx` tuning + `PenPrefabName` rows land in `TASK-029`) and `RemoteNames.luau`.
- Equipment dismantle & Boss drop Lobby broadcast (`TASK-028`).

## 3. Architecture & Safety Constraints
- **Pure Logic Boundary**: `PenWorldRules.luau` and `PenIdleRules.luau` MUST remain 100% pure Luau with `--!strict` (ZERO `game`, `workspace`, `RunService`, `CFrame`, `Vector3`, or Instance calls).
- **Zero Per-Frame Server Replication for Roaming**: Never replicate roaming companion positions from the server; server spawns each companion once per `visualSignature` change with attributes, and `PenWorldController.client.luau` smoothly drives client-local `CFrame` updates.
- **Signboard Adornee Preservation**: Swapping `FenceAssembly` in `LobbyWhiteboxAdapter.setPlotPenTier` MUST NEVER destroy or reparent `PenUpgradeSign`, `DummyUpgradeSign`, `OwnerSign`, `OwnerAvatarAnchor`, `PlotGround`, `EggSlot_1..4`, or `IdleDynamic`.
- **Stud-Scaled 3D Billboards Only**: Every Gold popup `BillboardGui` MUST use stud-based `UDim2.fromScale(4.4, 1.3)` — NEVER pixel `UDim2.fromOffset` — with `AutoLocalize = false` and `UITextSizeConstraint`.
- **Pooled Popups & Clean Teardown**: Pre-allocate a fixed popup pool (`24` entries) in `PenWorldController.client.luau`, reuse parts with zero per-tick `Instance.new`, and disconnect all `RBXScriptConnection`s + destroy `PenWorldFx` folder on `player.AncestryChanged`.

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Rules/PenWorldRules.luau`
```luau
--!strict
local PenWorldRules = {}

export type Vec2 = {
	x: number,
	z: number,
}

export type RoamBounds = {
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
}

export type PenTierVisual = {
	tier: number, -- 1..5
	prefabName: string, -- e.g. "PenFence_Lv1" .. "PenFence_Lv5" or custom sheet prefab
}

export type WanderConfig = {
	walkSpeedMin: number,
	walkSpeedMax: number,
	idleSecMin: number,
	idleSecMax: number,
	minStepDist: number,
	arrivalRadius: number,
	bobAmplitude: number,
	bobFrequency: number,
	turnRateRad: number,
	maxDt: number,
}

export type WanderAgent = {
	uid: string,
	x: number,
	z: number,
	yaw: number,
	state: "Idle" | "Walk",
	targetX: number,
	targetZ: number,
	speed: number,
	waitRemaining: number,
	walkPhase: number,
	bobY: number,
}

export type GoldEarner = {
	uid: string,
	x: number,
	y: number,
	z: number,
	goldPerSec: number,
}

export type GoldPopupSpec = {
	uid: string,
	x: number,
	y: number,
	z: number,
	amount: number,
	aggregated: boolean,
}

function PenWorldRules.defaultWanderConfig(): WanderConfig
function PenWorldRules.resolvePenTier(penLevel: number, explicitPrefabName: string?): PenTierVisual
function PenWorldRules.computeRoamBounds(boundsMin: Vec2, boundsMax: Vec2, wallMargin: number?): RoamBounds
function PenWorldRules.clampToBounds(pos: Vec2, bounds: RoamBounds): Vec2
function PenWorldRules.createWanderAgent(
	uid: string,
	startPos: Vec2,
	rng: () -> number,
	config: WanderConfig?
): WanderAgent
function PenWorldRules.stepWanderAgent(
	agent: WanderAgent,
	bounds: RoamBounds,
	dt: number,
	rng: () -> number,
	config: WanderConfig?
): WanderAgent
function PenWorldRules.selectGoldPopups(
	earners: { GoldEarner },
	reducedVfx: boolean,
	maxPopups: number?
): { GoldPopupSpec }

return PenWorldRules
```

#### Pure Logic Rules
1. **`defaultWanderConfig()`**:
   - `walkSpeedMin = 4.2`, `walkSpeedMax = 6.8`, `idleSecMin = 1.2`, `idleSecMax = 3.0`, `minStepDist = 4.0`, `arrivalRadius = 0.5`, `bobAmplitude = 0.35`, `bobFrequency = 9.0`, `turnRateRad = 7.5`, `maxDt = 0.25`.
2. **`resolvePenTier(penLevel, explicitPrefabName)`**:
   - Sanitize `penLevel`: if not finite or `< 1`, treat as `1`; otherwise `math.floor(penLevel)`.
   - Level-to-tier curve:
     - `1..2` -> `tier = 1`
     - `3..4` -> `tier = 2`
     - `5..6` -> `tier = 3`
     - `7..8` -> `tier = 4`
     - `9+` -> `tier = 5`
   - If `explicitPrefabName` is a string whose trimmed value is non-empty:
     - Extract optional `_Lv(%d+)` suffix; if present, clamp parsed tier to `1..5`, else keep level-derived `tier`.
     - Return `{ tier = tier, prefabName = trimmed }`.
   - Otherwise return `{ tier = tier, prefabName = "PenFence_Lv" .. tostring(tier) }`.
3. **`computeRoamBounds(boundsMin, boundsMax, wallMargin?)`**:
   - Default `wallMargin = 3.5` (clamped `>= 0`).
   - Normalize swapped bounds (`loX = math.min(boundsMin.x, boundsMax.x)`, `hiX = math.max(...)`, same for Z).
   - Shrink inward by `wallMargin`; if `lo + wallMargin > hi - wallMargin`, collapse both to midpoint `(lo + hi) * 0.5`.
4. **`createWanderAgent` & `stepWanderAgent`**:
   - Never mutate input `agent`; return a new `WanderAgent` table.
   - Clamp `rng()` outputs to `[0, 1)` (guarding against `NaN` or out-of-range mock values).
   - Guard `dt`: if `dt ~= dt` or `dt <= 0` or `dt == math.huge`, return cloned agent clamped inside `bounds`. Otherwise clamp `dt = math.min(dt, cfg.maxDt)`.
   - In `"Idle"`: decrement `waitRemaining` by `dt`, decay `bobY` to `0`. When `waitRemaining <= 0`, pick a random point `(targetX, targetZ)` inside `bounds` (up to 4 attempts to find a point at least `cfg.minStepDist` away when bounds span allows it), roll `speed` in `[walkSpeedMin, walkSpeedMax]`, and transition to `"Walk"`.
   - In `"Walk"`: move toward `(targetX, targetZ)` by `speed * dt` (without overshooting target), smoothly steer `yaw` toward `math.atan2(-dx, -dz)` (matching Roblox `-Z` forward convention) via shortest angular delta capped by `turnRateRad * dt`, advance `walkPhase += dt * bobFrequency`, set `bobY = math.abs(math.sin(walkPhase)) * bobAmplitude`. Upon reaching within `arrivalRadius` (or clamping cleanly inside `bounds`), transition to `"Idle"` with rolled `waitRemaining` in `[idleSecMin, idleSecMax]` and `bobY = 0`.
5. **`selectGoldPopups(earners, reducedVfx, maxPopups?)`**:
   - Filter out entries with non-finite or `<= 0` `goldPerSec` or non-finite coordinates.
   - If no valid earners, return `{}`.
   - If `reducedVfx == true`: sum all valid `goldPerSec` (clamped via `BigNumberRules.clamp`), compute the average `(x, y, z)` position across valid earners, and return a single `{ uid = "pen-aggregate", x = avgX, y = avgY, z = avgZ, amount = total, aggregated = true }`.
   - If `reducedVfx == false`: return up to `cap` (`maxPopups` default `24`, clamped `>= 1`) individual popups (`aggregated = false`), sorted deterministically by `goldPerSec` descending then `uid` ascending if `#valid > cap`.

### 4.2 `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`
1. Inside `buildWhiteboxTemplate`:
   - Add `FenceMount` Attachment to `PlotGround` at `Vector3.new(0, 0.5, 0)`.
   - Build the initial Lv1 fence inside a child `Model` named `"FenceAssembly"` (`WorldPivot = CFrame.new(0, 0, 0)`) containing `FenceBack`, `FenceLeft`, `FenceRight`, `FenceFrontLeft`, `FenceFrontRight`, `FenceLintel`.
   - Keep `PenUpgradeSign`, `DummyUpgradePost`, `DummyUpgradeSign`, `OwnerSign`, `EggSlot_1..4`, `DummyAutoRing`, and `TrainingDummy` directly under the plot `Model` (NOT inside `FenceAssembly`).
   - Store `side` on the plot via `plot:SetAttribute("PlotSideLength", config.plotSideLength)` and initialize `PenLevel = 1`, `PenVisualTier = 1`, `PenPrefabName = "PenFence_Lv1"`.
2. Export `LobbyWhiteboxAdapter.setPlotPenTier(slotIndex: number, penLevel: number, explicitPrefabName: string?)`:
   - Look up `plot = plotsBySlot[slotIndex]`; return if `nil`.
   - Resolve `visual = PenWorldRules.resolvePenTier(penLevel, explicitPrefabName)`.
   - If `plot:GetAttribute("PenPrefabName") == visual.prefabName` and `plot:FindFirstChild("FenceAssembly") ~= nil`, update `PenLevel` attribute and return.
   - Destroy existing `plot:FindFirstChild("FenceAssembly")`.
   - Check `ServerStorage:FindFirstChild("Prefabs")` for a `Model` named `visual.prefabName`:
     - If found: clone it, rename to `"FenceAssembly"`, `PivotTo(plot:GetPivot())`, parent to `plot`.
     - Else: construct whitebox `FenceAssembly` via `buildWhiteboxFenceTier(side, visual.tier)`, `PivotTo(plot:GetPivot())`, parent to `plot`:
       - **Tier 1 (`PenFence_Lv1`)**: Wood (`120, 86, 54`), height `6.0`.
       - **Tier 2 (`PenFence_Lv2`)**: WoodPlanks (`94, 62, 36`), height `6.6`, 4 corner timber pillars + iron (`78, 86, 98`, `Metal`) horizontal trim bands.
       - **Tier 3 (`PenFence_Lv3`)**: Metal (`72, 80, 96`), height `7.2`, 4 corner iron towers + heavy gate lintel arch.
       - **Tier 4 (`PenFence_Lv4`)**: Slate (`214, 202, 178`, Beast Bone tone), height `8.0`, 4 corner bone pillars with golden `Neon` rune inlays (`#F59E0B`).
       - **Tier 5 (`PenFence_Lv5`)**: Basalt (`46, 38, 54`, Sovereign Citadel), height `8.8`, 4 corner citadel towers with crimson `Neon` rune bands (`#EF4444`) and subtle gate `PointLight` (`Brightness = 1.4`, `Range = 18`, `Shadows = false`).
   - Set attributes `PenLevel`, `PenVisualTier = visual.tier`, `PenPrefabName = visual.prefabName`.
3. In `setPlotOwner(slotIndex, userId, displayName)`:
   - When `ownerId == 0`, call `LobbyWhiteboxAdapter.setPlotPenTier(slotIndex, 1, nil)` so vacated plots revert cleanly to Lv1.

### 4.3 `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
1. In `refreshVisuals(session, now)`:
   - Resolve `levelCfg = config and config.pen.penLevels[session.profile.penLevel]`.
   - Call `LobbyWhiteboxAdapter.setPlotPenTier(session.slotIndex, session.profile.penLevel, if levelCfg ~= nil then levelCfg.penPrefabName else nil)`.
   - When creating each `Companion` `Part` for `session.profile.penMonsters`:
     - Compute `monsterGoldPerSec = if config ~= nil then PenIdleRules.getMonsterGoldPerSec(monster, config.pen, session.profile.penLevel) else 0`.
     - Set attributes on `token`:
       - `token:SetAttribute("CompanionUid", monster.uid)`
       - `token:SetAttribute("MonsterId", monster.monsterId)`
       - `token:SetAttribute("GradeId", monster.gradeId)`
       - `token:SetAttribute("GoldPerSec", monsterGoldPerSec)`
       - `token:SetAttribute("BaseHeight", 1.5)`

### 4.4 `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau`
1. **Lobby & Companion Tracking**:
   - Watch `Workspace.WildHunterLobby` for `Plot_*` models, their `IdleDynamic` folders, and `BasePart` children with `GetAttribute("CompanionUid") ~= nil`.
   - For each tracked plot, read `PenBoundsMin` and `PenBoundsMax` attachments on `PlotGround` (fallback `(-22, -22)` to `(22, 22)`) and compute `roamBounds = PenWorldRules.computeRoamBounds(...)`.
   - Maintain a per-plot table of active companion roam states keyed by `BasePart`, initializing `startPos` from `(plotPivot:PointToObjectSpace(part.Position))` so companions start roaming smoothly from their server spawn spot.
   - Clean up removed companions / plots automatically via `ChildRemoved` / `Destroying`.
2. **Autonomous Roaming (`RunService.Heartbeat`)**:
   - Measure distance from `Workspace.CurrentCamera.CFrame.Position` (or local character root) to each plot pivot.
   - Skip stepping non-owned plots beyond `170` studs (`CULL_DISTANCE`).
   - For active plots, step each companion with `PenWorldRules.stepWanderAgent(agent, roamBounds, dt, rng)` and apply:
     ```luau
     part.CFrame = plotPivot * CFrame.new(nextAgent.x, baseHeight + nextAgent.bobY, nextAgent.z) * CFrame.Angles(0, nextAgent.yaw, 0)
     ```
3. **1s Floating Gold Income Popups**:
   - Pre-allocate `24` pooled popup entries (`Part` + stud-scaled `BillboardGui` `UDim2.fromScale(4.4, 1.3)` + `TextLabel` with `UIThemeTokens.COLORS.AccentGold` + dark stroke + `UITextSizeConstraint` `14..32`, `AutoLocalize = false`) stored under a client-only `Workspace.PenWorldFx` folder.
   - Accumulate `goldTickAccum += dt`; every `1.0s` (`while goldTickAccum >= 1.0`), locate the local player's owned plot (`OwnerUserId == player.UserId`).
   - If `ClientSettingsStore.get().showDamageText` is `true`, gather `GoldEarner` entries from the owned plot's active companions (`GoldPerSec > 0`, using current world `part.Position + Vector3.new(0, 2.2, 0)`), call `PenWorldRules.selectGoldPopups(earners, ClientSettingsStore.get().reducedVfx, 24)`, and spawn pooled popups formatted with:
     ```luau
     Localization.getText(LocalizationKeys.Pen_Popup_GoldTick, nil, {
         amount = BigNumberRules.format(spec.amount),
     })
     ```
   - Animate active popups over `0.95s` rising `+2.2` studs and fading `TextTransparency` smoothly from `0` to `1` during the second half (`alpha > 0.45`).
4. **Tier Upgrade Audio Cue**:
   - Watch `PenVisualTier` attribute changes on the owned plot: when `nextTier > prevTier` (strictly greater, ignoring initial bind or reset to 1 on leave), call `SoundManager.playCue("Upgrade")`.
5. **Localization Key (`src/localization/WildHunter.csv`)**:
   | Key | `Source` (`en-us`) | `ko` |
   |---|---|---|
   | `Pen.Popup.GoldTick` | `+{amount}G` | `+{amount}G` |

   Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` after editing `WildHunter.csv`.

## 5. Edge Cases to Verify
1. **Pen Upgrade Tier Swapping Without Breaking Signboards**: Upgrading Pen from Lv1 -> Lv3 -> Lv5 -> Lv9 swaps `FenceAssembly` across all 5 tiers while leaving `PenUpgradeSign`, `OwnerSign`, `OwnerAvatarBillboard`, and `EggSlot_1..4` untouched and functional.
2. **Explicit `PenPrefabName` Override & Missing Column Fallback**: If `FacilityUpgradeDataSheet` omits `PenPrefabName` or leaves it blank, `resolvePenTier` cleanly maps `Lv 1..2 -> Lv1`, `3..4 -> Lv2`, `5..6 -> Lv3`, `7..8 -> Lv4`, `9+ -> Lv5`; if an explicit prefab name is provided, it is preserved verbatim.
3. **Roam Boundary & Bad `dt` Safety**: 500+ wander steps never leave `[minX, maxX] × [minZ, maxZ]` even with `dt = 0`, `dt = -1`, `dt = NaN`, `dt = math.huge`, `dt = 10`, swapped bounds, or out-of-bounds initial positions.
4. **`reducedVfx` & `showDamageText` Respect**: `selectGoldPopups(..., true)` aggregates all valid earners into 1 centered popup; `0`/negative/`NaN` earners are ignored cleanly; disabling `showDamageText` emits zero popups.
5. **Plot Release Reset**: Leaving the server reverts the vacated plot back to `PenFence_Lv1` (`PenVisualTier = 1`) and removes all dynamic companions so the next player gets a clean Lv1 Pen.

## 6. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/PenWorldRules.spec.luau` passes all assertions (tier resolution, explicit prefab override, bounds clamping, 500-step wander invariants, bad `dt`/RNG safety, `selectGoldPopups` normal + `reducedVfx` aggregation, `IdleSessionDomain.buildConfig` optional `PenPrefabName`).
- [ ] `src/localization/WildHunter.csv` is synced via `scripts/sync-content.ps1 -LocalizationOnly` (`WildHunter.rojo.csv` + `LocalizationKeys.luau`) with zero missing EN/KO translations.
- [ ] All created/modified files start with `--!strict`, use zero hardcoded player-facing UI strings, use stud-scaled `BillboardGui` (`UDim2.fromScale`), and cleanly disconnect all connections on teardown.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
- [ ] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.
