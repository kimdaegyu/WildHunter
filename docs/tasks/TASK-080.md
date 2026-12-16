# TASK-080: 1F Pen 2x Expansion, Signboards, Spawn Unification & Offline Gold Modal

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Double each 1F Pen's depth (`50x100`, extending radially outward) with 8 wall-aligned cage pads (`EggSlot_1..8`), move the Training Dummy + upgrade sign 12 studs to the entrance's viewer-left, raise the floating owner profile 1.5x (removing `OwnerSign`), make both owner and visitor upgrade signboards legible from far away (`MaxDistance = 200`), unify all 1F spawns/returns to the training exit facing the Pen, and replace the offline gold toast banner with a confirmable modal popup.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Table/ConstDataSheet.xlsx` (then run `scripts/sync-content.ps1` to update `ConstDataSheet.txt`)
- `src/localization/WildHunter.csv` (then run `scripts/sync-content.ps1` to regenerate `WildHunter.rojo.csv` & `LocalizationKeys.luau`)
- `src/ReplicatedStorage/Shared/Rules/LobbyLayoutRules.luau`
- `src/ReplicatedStorage/Shared/Rules/EnvironmentRules.luau`
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` (only if `placeCharacter` needs facing CFrame from `IdleLoopAdapter.getLobbyReturnCFrame`)
- `src/StarterPlayer/StarterPlayerScripts/Client/LobbySignboardController.client.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau`
- `scripts/studio/generate_flat_terrain.luau`
- `tests/unit/LobbyLayoutRules.spec.luau`
- `tests/unit/EnvironmentRules.spec.luau`
- `tests/unit/IdleSessionDomain.spec.luau` (if snapshot adds `offlineElapsedSec`)

### Out of Scope (Do NOT touch)
- R15 Training Dummy rig, hit-spin animations, clockwise orbit auto-attack, ring color, or removing `DummyName` (handled in `TASK-081`).
- Changing `PenEggMaxQueue` from 4 to 8, cage slot locking (`slotIndex`), cage countdown timer, or `IdleDynamic` companion diff-reconciliation (handled in `TASK-082`).
- Dungeon combat, equipment, or DataStore schema changes.

## 3. Reference (Optional — KDS Reuse)
- Reuse existing `src/StarterPlayer/StarterPlayerScripts/Client/UI/Components/ModalShell.luau` and `PopButton.luau` for the Offline Earnings confirmation modal.

## 4. Specification & Data Contracts

### 4.1 `ConstDataSheet.xlsx` Changes
Update / add these rows and run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1`:
| Key | Value | Type | Desc |
|---|---|---|---|
| `LobbyPlotCenterDist` | `155` | `number` | Distance in studs from lobby origin (0,0) to each rectangular plot center (keeps front gate at 105 studs) |
| `LobbyPlotSideLength` | `50` | `number` | Front width in studs of each player plot (Pen width) |
| `LobbyPlotDepth` | `100` | `number` | Radial depth in studs of each player plot (2x width, back wall at 205 studs) |
| `LobbyPlotDummyOffset` | `59` | `number` | Distance in studs from plot center toward (0,0) to Training Dummy (`155 - 59 = 96`, 9 studs in front of gate) |
| `LobbyPlotDummyLateralOffset` | `12` | `number` | Lateral offset along plot local +X (viewer-left of gate) in studs for Training Dummy |
| `LobbyOwnerAvatarHeightY` | `24.75` | `number` | Height in studs of OwnerAvatarAnchor above PlotGround (1.5x original 16.5) |
| `DummyExitOffsetRightStuds` | `-8` | `number` | Signed offset along plot local +X from Training Dummy on exit (negative = viewer-right / gate side, local x = +4) |

### 4.2 Localization (`src/localization/WildHunter.csv`)
Add EN (`Source`) + KO (`ko`) rows:
- `Offline.Modal.Title`: `Offline Earnings` / `오프라인 보상`
- `Offline.Modal.Elapsed`: `Away for {duration}` / `오프라인 경과: {duration}`
- `Offline.Modal.GoldEarned`: `+{amount} Gold Earned!` / `+{amount} 골드 획득!`
- `Offline.Modal.RateNote`: `Pen Income: +{rate}/s` / `현재 울타리 수익: +{rate}/초`
- `Offline.Modal.Confirm`: `OK` / `확인`
- `Sign.OtherLevel`: `Lv.{level}` / `Lv.{level}`

### 4.3 Pure Layout Rules (`LobbyLayoutRules.luau` & `EnvironmentRules.luau`)
```luau
-- LobbyLayoutRules.luau additions (preserve existing field compatibility):
export type LobbyLayoutConfig = {
	maxPlayers: number,
	plotCenterDist: number,
	plotSideLength: number,
	plotDepth: number?,            -- defaults to plotSideLength if nil
	dummyOffset: number,
	dummyLateralOffset: number?,   -- defaults to 0; +X = viewer-left when facing gate from plaza
	eggSlotCount: number?,         -- defaults to 8
	groundY: number?,
}

export type PlotTransform = {
	slotIndex: number,
	angleRad: number,
	plotCenter: Vec3,
	facingToOrigin: Vec2,
	dummyPos: Vec3,
	dummyFacing: Vec2,
	eggLocalOffsets: { Vec2 },
	penInnerHalfSize: number,      -- legacy: inner half-width = max(1, width/2 - 3)
	penInnerHalfWidth: number,     -- max(1, width/2 - 3)
	penInnerHalfDepth: number,     -- max(1, depth/2 - 3)
}

export type SpawnTransform = {
	position: Vec3,
	lookTarget: Vec3,
}
```
1. **Coordinate convention**: Plot `LookVector` (`local -Z`) points toward origin `(0, 0, 0)`. Plot `RightVector` (`local +X`) is `(-facingZ, facingX)` which is **viewer-left** when standing in the plaza looking at the Pen gate.
2. **Dummy world position**:
   - `rightX = -facingZ`, `rightZ = facingX`
   - `dummyPos = plotCenter + facingToOrigin * dummyOffset + right * dummyLateralOffset`
3. **8 wall-aligned cage slots (`eggLocalOffsets`)**:
   - Arranged in a **single straight line** hugging the inner right wall (`x = -(width / 2 - 3.5)`, i.e. `-21.5` for `width = 50`) starting near the entrance (`-Z`) toward the back (`+Z`).
   - For `count >= 2`: `startZ = -(depth / 2) + 8`, `endZ = (depth / 2) - 8`, `step = (endZ - startZ) / (count - 1)`. For `depth = 100, count = 8`: `z = -42, -30, -18, -6, +6, +18, +30, +42`. For `count == 1`: `z = 0`.
   - `EggSlot_1` is closest to the entrance (`z = -42`); `EggSlot_8` is farthest (`z = +42`).
4. **`checkPlotsNonOverlapping(plots, width, depth?)`**:
   - Must validate that adjacent plots do not overlap along their inner/front corners (`frontCenter = plotCenter + facingToOrigin * (depth / 2)`): minimum chord between inner edges > `width` (or for square fallback when `depth == nil`, preserve existing `sideLength` check so existing unit tests stay green).
5. **Unified Spawn Helper (`LobbyLayoutRules.computeLobbySpawn(plot, depth, exitOffsetStuds): SpawnTransform`)**:
   - `position`: `dummyPos + right * exitOffsetStuds` (with `exitOffsetStuds = -8`, local `x = +4, z = -59`, which is 2 studs outside the 6-stud dummy ring on the gate side).
   - `lookTarget`: gate center `plotCenter + facingToOrigin * (depth / 2)` (local `x = 0, z = -50`), so the character faces directly into their Pen.
6. **`EnvironmentRules.luau` + `scripts/studio/generate_flat_terrain.luau`**:
   - Add `EnvironmentRules.lobbyPenYardDimensions(innerHalfWidth, innerHalfDepth, plotWidth, plotDepth): (number, number)` (keeping `lobbyPenYardSize` for compatibility).
   - Update `generate_flat_terrain.luau` to paint rectangular dirt yards `(yardW x yardD)` using `LobbyPlotDepth` and `LobbyPlotDummyLateralOffset` so the Terrain dirt matches the expanded pen and shifted dummy pad.

### 4.4 3D Lobby & Signboard Visuals (`LobbyWhiteboxAdapter.luau` & `LobbySignboardController.client.luau`)
1. **Rectangular Plot (`buildWhiteboxTemplate` & `buildWhiteboxFenceTier(width, depth, tier)`)**:
   - `PlotGround.Size = Vector3.new(width, 1, depth)`, attributes `PlotSideLength = width`, `PlotDepth = depth`, `DummyLateralOffset = lateral`.
   - `PenBoundsMin = (-width/2, 0.5, -depth/2)`, `PenBoundsMax = (width/2, 0.5, depth/2)`.
   - `FenceBack` width `width` at `z = +edgeZ`; `FenceLeft`/`FenceRight` depth `depth` at `x = ±edgeX`; `FenceFrontLeft`/`FenceFrontRight` at `z = frontZ = -edgeZ + (if tier > 1 then 0.5 else 0)`.
   - Corner pillars placed at `(±cornerX, y, ±cornerZ)`.
   - `EggSlot_1..8` created from `eggOffsets` (`4 x 0.35 x 4` pads with `EggSlot_1..8` Attachments).
   - `DummyAnchor`, `TrainingDummy`, `DummyAutoRing` centered at `(lateral, ..., -dummyOffset)`.
   - `DummyUpgradePost` and `DummyUpgradeSign` moved to the **viewer-left of the dummy**: `x = lateral + 6.8` (`+18.8`), `z = -dummyOffset`.
2. **Owner Profile Anchor (`OwnerAvatarAnchor`)**:
   - Position: `Vector3.new(0, avatarHeightY, -depth / 6)` (front 1/3 depth of the pen, height read from `LobbyOwnerAvatarHeightY = 24.75`).
   - Raise `OwnerAvatarBillboard.MaxDistance` from `180` to `260`.
3. **Remove `OwnerSign` completely**:
   - Do NOT create `OwnerSign`, `OwnerSurface`, or `OwnerBillboard` in `buildWhiteboxTemplate`.
   - In `setPlotOwner`, remove the `OwnerSign` update block (if a legacy pre-authored template happens to contain `OwnerSign`, destroy or hide it on clone).
4. **Replicate `DummyLevel` on Plot**:
   - In `LobbyWhiteboxAdapter.setPlotDummyTier`, set `plot:SetAttribute("DummyLevel", dummyLevel)` (and reset to `1` when `ownerId == 0`), matching `PenLevel`.
5. **Far-Distance Signboards for Own + Other Players' Plots (`LobbySignboardController.client.luau`)**:
   - Change `SurfaceGui.MaxDistance` from `45` to `200` (and keep `LightInfluence = 0`).
   - Increase readability: `CanvasSize = Vector2.new(480, 300)`, title `MaxTextSize = 44`, level `MaxTextSize = 38`, button `MaxTextSize = 36`.
   - **Own plot**: displays Title + Level (`Lv.X -> Lv.Y` or `MAX`) + clickable Upgrade Cost button (existing behavior).
   - **Other players' owned plots (`OwnerUserId > 0 and OwnerUserId ~= LocalPlayer.UserId`)**: attach lightweight read-only `SurfaceGui` (`MaxDistance = 200`, `Active = false`) to their `PenUpgradeSign` and `DummyUpgradeSign` showing Title + current level (`Sign.OtherLevel`, reacting to `PenLevel` / `DummyLevel` / `OwnerUserId` attribute changes). Hide signboards on unowned plots (`OwnerUserId == 0`).

### 4.5 Unified Spawn, Return & Initial Camera Facing (`IdleLoopAdapter.luau` + `DungeonRuntimeAdapter.luau`)
1. Expose `IdleLoopAdapter.getLobbyReturnCFrame(userId: number): CFrame?` computed via `LobbyLayoutRules.computeLobbySpawn` (position at `(exitPos.x, groundY + 4, exitPos.z)` looking horizontally at gate center `(gatePos.x, groundY + 4, gatePos.z)`). Keep `getLobbyReturnPosition(userId)` returning `cf.Position`.
2. **Initial Join + Lobby Respawn**: In `IdleLoopAdapter.onPlayerAdded` and `player.CharacterAdded`, when the player is in the 1F lobby (not inside a dungeon floor; check `player:GetAttribute("ActiveFloor")`), teleport `HumanoidRootPart.CFrame` to `getLobbyReturnCFrame(userId)` (deferring 1 frame if needed until `HumanoidRootPart` exists).
3. **Dungeon Return**: In `DungeonRuntimeAdapter.luau`, use `IdleLoopAdapter.getLobbyReturnCFrame(userId)` so returning from a dungeon places the player at the exact same spot facing their Pen.
4. **Initial Camera Snap (Client)**: When `IdleHudController` (or `LobbySignboardController`) detects initial spawn in lobby, set `Workspace.CurrentCamera.CFrame` once to look along the character's forward vector toward the Pen (without locking camera control).

### 4.6 Offline Gold Confirmation Modal (`IdleSessionDomain.luau` + `IdleLoopAdapter.luau` + `IdleHudController.client.luau`)
1. Track `offlineElapsedSec: number` alongside `offlineEarned: number` on join (`IdleSessionDomain.onJoin` already credits `offlineEarned` to `profile.gold` immediately; compute `cappedElapsed = math.min(math.max(0, now - profile.lastActiveUnix), effectiveCapSec)` and include `offlineElapsedSec` in `IdleSnapshot`).
2. In `IdleLoopAdapter.luau`, keep `offlineEarned` & `offlineElapsedSec` in the snapshot until acknowledged or for `30` seconds (plus add an optional `AckOfflineReward` action or client-side `offlineModalShown` latch so the modal opens **once** per join).
3. In `IdleHudController.client.luau`:
   - Remove the auto-fading `OfflineReward` top banner usage for offline gold (keep the toast bar solely for cage/action feedback).
   - Build an `OfflineRewardModal` using `ModalShell.create` (centered on `ResponsiveCanvas`, `width = 560, height = 380`) displaying:
     - Title (`Offline.Modal.Title`)
     - Elapsed time formatted as `Xh Ym` / `Xm Ys` / `Xs` (`Offline.Modal.Elapsed`)
     - Gold earned prominently in gold accent (`Offline.Modal.GoldEarned`, formatted via `BigNumberRules.format`)
     - Current Pen gold/sec note (`Offline.Modal.RateNote`)
     - Single `PopButton` (`Primary` variant, `Offline.Modal.Confirm`) that plays `UiClick` and closes the modal.
   - Open automatically once on join when `offlineEarned > 0`.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/LobbyLayoutRules.spec.luau` verifies `50x100` rectangular plots (`plotCenterDist = 155`, `plotSideLength = 50`, `plotDepth = 100`), non-overlap across 12 plots, `dummyLateralOffset = 12` world math, 8 wall-aligned `eggLocalOffsets` ordered from entrance (`-Z`) to back (`+Z`), and `computeLobbySpawn` facing the gate.
- [ ] `tests/unit/EnvironmentRules.spec.luau` verifies rectangular `lobbyPenYardDimensions` + edge cases (NaN/0/negative).
- [ ] `tests/unit/IdleSessionDomain.spec.luau` verifies `offlineElapsedSec` is capped by `offlineCapSeconds` and `offlineEarned` is still credited immediately on join.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` succeeds cleanly after `.xlsx` and `.csv` edits.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + Excel/Localization checks + `lune`).
- [ ] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-080.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (leave R15 dummy / orbit combat for TASK-081 and PenEggMaxQueue=8 / slotIndex / cage timer / roaming diff for TASK-082).
After editing ConstDataSheet.xlsx and WildHunter.csv, run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1`.
Then run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, and report changed files and test summary concisely.
```

## 7. Implementation Result
- `verify.ps1`: `PASS 574/574 (73 files)`. Localization `376 -> 382` keys.
- 1F plots are `50x100` at center distance `155`, dummy shifted `+12` local X, 8 wall cage pads, spawn faces the gate. `OwnerSign` is not built. Offline gold opens a confirm modal; `PenEggMaxQueue` stays 4.
- Const expectations in `BossTimelines.spec.luau` and `Zone1EconomyBalance.spec.luau` follow the new sheet. `docs/GDD.md` / `docs/DATA_SCHEMA.md` still describe the previous square plot (`REVIEW NEEDED` in the solo ledger).
- Studio: delete a previously saved `ServerStorage.Prefabs.PlayerPlotTemplate` if the pen is still square, then rerun `scripts/studio/generate_flat_terrain.luau`. R15 dummy / orbit combat remain `TASK-081`. Cage queue, slot lock, timer, and roaming diff remain `TASK-082`.
