# TASK-083: Training Dummy Floor Alignment, Space Exit Unstick, Camera Focus & Overhead Upgrade Billboard

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Fix four playtest issues from `TASK-080..082` plus one HUD-hatch spawn gap: seat `DummyAutoRing` and `TrainingDummy` flush on the real ground surface, eliminate stuck WASD keys after Space-exiting auto-train, focus `CurrentCamera` on the Training Dummy during auto-train (restoring to the player `Humanoid` on exit), and move `DummyUpgradeSign` to a 360°-facing overhead `BillboardGui` above the Training Dummy so orbiting weapons never clip into it.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/DummyAutoTrainRules.luau`
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/LobbySignboardController.client.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau` (only Touch Jump exit trigger bridge)
- `tests/unit/DummyAutoAndIdleCarryDomain.spec.luau`

### Out of Scope (Do NOT touch)
- `ConstDataSheet.xlsx`, `WildHunter.csv`, `DataConfig.luau`, or `LobbyLayoutRules.luau` plot dimensions (`50x100`).
- R15 dummy 3-stage spin curves (`DummyReactionRules.luau`), weapon LMB combo data, or cage slot/timer logic (`PenWorldController.client.luau`).
- Dungeon combat or equipment systems.

## 3. Reference (Optional — KDS Reuse)
- Follow existing `BillboardGui` stud-based sizing (`UDim2.fromScale(w, h)`) and `UITheme` panel styling in `LobbySignboardController.client.luau`.

## 4. Specification & Data Contracts

### 4.1 Ground-Flush `DummyAutoRing` & `TrainingDummy` (`LobbyWhiteboxAdapter.luau`)
**Root Cause**: `PlotGround` sits at `CFrame.new(0, -0.5, 0)` and is `model.PrimaryPart` with zero `PivotOffset`, so `clone:PivotTo(CFrame.lookAt(Vector3.new(x, 0, z), ...))` shifts the entire plot `+0.5` studs upward; combined with Smooth Terrain walk surface sitting slightly below `Y = 0`, `DummyAutoRing` floats ~`0.6-1.0` stud above the ground and buries the character's feet.
1. Set `ground.PivotOffset = CFrame.new(0, 0.5, 0)` on `PlotGround` in `buildWhiteboxTemplate` (and when cloning a template without it in `placePlot`) so `clone:PivotTo(Y = 0)` places the top surface of `PlotGround` at exact `Y = 0`.
2. Make `DummyAutoRing` thin: `size = Vector3.new(0.06, autoRadius * 2, autoRadius * 2)` at local `Y = 0.04` (bottom `0.01`, top `0.07` above floor).
3. In `placePlot`, after `clone:PivotTo(...)`, when `hasTerrainFloor == true`, probe the actual `Workspace.Terrain` walk surface at `DummyAutoRing`'s world `(X, Z)` using a downward `Workspace:Raycast` (`origin = Vector3.new(wx, 12, wz)`, `dir = Vector3.new(0, -24, 0)`, `RaycastParams` with `FilterType = Include`, `FilterDescendantsInstances = { Workspace.Terrain }`):
   - If hit (`surfaceY = hit.Position.Y`, clamped to `[groundY - 3, groundY + 3]`):
     - Compute `deltaY = surfaceY - (groundY)` and shift `DummyAutoRing` so its center sits at `surfaceY + 0.04` (just `0.01` stud above the terrain surface — zero floating, zero foot clipping, zero Z-fighting).
     - Shift `TrainingDummy`'s anchored parts (`HumanoidRootPart`, `Post`) and `PlotGround.DummyAnchor` by `deltaY` (or align `Post` bottom to `surfaceY`, `HumanoidRootPart` to `surfaceY + 3.0`) so the wooden dummy stands flush on the exact same floor surface as the ring and player's feet.
   - Note: `Motor6D` limb parts follow `HumanoidRootPart` automatically because they are unanchored and welded via `Motor6D`.

### 4.2 Fix Space-Exit Auto-Walk-Back Bug (`LobbySignboardController.client.luau`, `DummyAutoTrainRules.luau`, `CombatController.client.luau`, `IdleLoopAdapter.luau`)
**Root Cause**: `WildHunterDummyAutoMoveLock` in `LobbySignboardController.client.luau` sinks **all** `WASD`/`Arrow` input states including `Enum.UserInputState.End`. When a player holds `W`/`A` to walk into the dummy ring and releases the key during training, Roblox's `PlayerModule.Keyboard` never receives `KeyUp` and keeps that movement direction permanently stuck; the instant Space restores `WalkSpeed`, the character immediately walks straight back into the ring and re-enters auto-train.
1. **Remove `WildHunterDummyAutoMoveLock` completely** from `LobbySignboardController.client.luau` (and its `UnbindAction` call in `cleanup`). Do NOT sink `WASD`/Arrow keys via `ContextActionService`; `humanoid.WalkSpeed = 0` + `humanoid.AutoRotate = false` + orbit `CFrame` already lock position during training while letting Roblox's `ControlModule` receive genuine `KeyUp` events cleanly.
2. **Raise `reentryCooldownSec` default** in `DummyAutoTrainRules.defaultConfig()` from `0.60` to `1.0` so accidental brief movement right after Space exit cannot bounce back in immediately.
3. **Clean Exit State & Facing**:
   - In `LobbySignboardController.triggerExit()`:
     - Set `autoState = exitResult.state`, `DummyAutoTraining = false`, hide banner, reset ring color, restore camera subject (4.3), restore movement (`WalkSpeed`, `AutoRotate = true`), and call `exitHumanoid:Move(Vector3.zero)` to clear any residual move vector.
     - Orient `charRoot.CFrame` at `(pos.x, charRoot.Position.Y, pos.z)` looking horizontally toward the Pen gate (not world `-Z`), zero horizontal `AssemblyLinearVelocity`, and fire `actionEvent:FireServer("ExitDummyTrain")`.
   - In `IdleLoopAdapter.luau` (`action == "ExitDummyTrain"`): orient `root.CFrame` at `(exitPos.x, root.Position.Y, exitPos.z)` looking toward the Pen gate (consistent with `getLobbyReturnCFrame`), zeroing horizontal velocity.
4. **Touch Jump Exit Sync**:
   - In `CombatController.client.luau` (`Hud.tryTouchJump`), when `DummyAutoTraining == true`, increment a local player attribute `DummyAutoExitRequestSerial` (in addition to `trainingHumanoid.Jump = true`) and listen to `DummyAutoExitRequestSerial` in `LobbySignboardController` to call `triggerExit()` directly so mobile Touch Jump exits reliably through the exact same client+server path as Space.

### 4.3 Camera Focus on Training Dummy During Auto-Train (`LobbySignboardController.client.luau`)
1. Add helper functions `focusCameraOnDummy(dummy: Model)` and `restoreCameraToPlayer()`:
   - Track `cameraFocusedOnDummy: boolean = false`.
   - On entering/while `autoState.isTraining == true`:
     - Find `dummyRoot` (`dummy.PrimaryPart` or `dummy:FindFirstChild("HumanoidRootPart")`).
     - If `Workspace.CurrentCamera ~= nil` and `dummyRoot ~= nil` and `Workspace.CurrentCamera.CameraSubject ~= dummyRoot`:
       - Keep `CameraType = Enum.CameraType.Custom` (so players can still drag/zoom freely with mouse/touch without motion sickness).
       - Set `Workspace.CurrentCamera.CameraSubject = dummyRoot`.
       - Set `cameraFocusedOnDummy = true`.
   - On exiting (`triggerExit`, `stopAutoTrain`, character respawn/death, carrying cage, or `cleanup`):
     - If `cameraFocusedOnDummy`:
       - Set `cameraFocusedOnDummy = false`.
       - If `Workspace.CurrentCamera ~= nil`: set `Workspace.CurrentCamera.CameraSubject` back to the player's current `Humanoid` (if alive/present).
2. Listen to `Workspace:GetPropertyChangedSignal("CurrentCamera")` so if the camera instance is replaced, focus/restore re-applies cleanly.

### 4.4 Move `DummyUpgradeSign` Above the Training Dummy's Head (`LobbyWhiteboxAdapter.luau` + `LobbySignboardController.client.luau`)
**Root Cause**: The old ground sign at `x = lateral + 6.8` (`+18.8`, width `5.8` -> inner edge `+15.9`) sat directly inside the `6`-stud ring and `4.5`-stud orbit path, causing the character and weapon to clip through the board.
1. **Remove Ground Post & Board (`LobbyWhiteboxAdapter.luau`)**:
   - Do NOT create `DummyUpgradePost` or `DummyUpgradeSign` parts in `buildWhiteboxTemplate`.
   - In `buildTrainingDummy`, add an Attachment named `DummyUpgradeAnchor` on `HumanoidRootPart` at `Position = Vector3.new(0, 5.4, 0)` (world `Y ≈ surfaceY + 8.4`, well above the dummy's head top at `Y ≈ 5.6` and above the floating mastery popup's spawn height).
   - If a legacy template in `ServerStorage.Prefabs.PlayerPlotTemplate` contains `DummyUpgradePost` or `DummyUpgradeSign`, leave no error and prefer `TrainingDummy.HumanoidRootPart.DummyUpgradeAnchor`.
2. **Overhead Clickable `BillboardGui` (`LobbySignboardController.client.luau`)**:
   - Replace `dummyGui` (`SurfaceGui`) with a stud-sized `BillboardGui`:
     - `Name = "DummyUpgradeGui"`
     - `Size = UDim2.fromScale(6.6, 3.8)` (stud-based, per `UI_GUIDELINES.md` — NEVER pixel `fromOffset` on `BillboardGui`)
     - `StudsOffset = Vector3.new(0, 0, 0)` (anchored directly on `DummyUpgradeAnchor` at `Y + 5.4` above `HumanoidRootPart`)
     - `MaxDistance = 200`
     - `LightInfluence = 0`
     - `AlwaysOnTop = false`
     - `Active = true` (clickable when parented to `playerGui` with `Adornee = dummyAnchor`)
     - Reuse the same styled Panel / Title / LevelLabel / clickable UpgradeButton layout (`UITheme`, `TextScaled = true`, `UITextSizeConstraint`).
   - **Visitor Plots (other players' owned plots)**:
     - Attach a read-only `BillboardGui` (`Size = UDim2.fromScale(5.6, 2.4)`, `MaxDistance = 200`, `Active = false`) to their `DummyUpgradeAnchor` showing Title + `Lv.{DummyLevel}` (matching the read-only `PenUpgradeSign` behavior).
   - **Mastery Popup Non-Overlap**:
     - Spawn `+X` mastery popups at `dummyRoot.Position + Vector3.new(0, 1.8, 0)` rising `+1.6` studs (stays between `Y ≈ 4.8` and `6.4`, cleanly underneath the overhead upgrade billboard whose bottom sits near `Y ≈ 6.5–7.0`).

### 4.5 Audit Bonus Fix: HUD `HatchEgg` Spawn-at-Cage Parity (`IdleLoopAdapter.luau`)
In `IdleLoopAdapter.luau` (`action == "HatchEgg"` around line 1550):
- Capture `hatchedOk, nextProfile, monster, hatchedSlot` from `IdleSessionDomain.hatchEgg(...)` (just like `hatchEgg(session, eggUid)` helper does), and when `monster ~= nil` and `hatchedSlot ~= nil`, set `session.pendingSpawnUid = monster.uid` and `session.pendingSpawnSlot = hatchedSlot` before `commitProfile` so hatching from the HUD button ALSO spawns the new beast directly at its opened cage pad.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/DummyAutoAndIdleCarryDomain.spec.luau` verifies updated `reentryCooldownSec` (`1.0`) blocks re-entry until `nowSec >= exitTime + 1.0`, and verifies `exitByJump` leaves `isTraining = false` with `exitPosition` outside `autoRadiusStuds`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + Excel/Localization checks + `lune`).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.
- [x] All `BillboardGui` sizes use `UDim2.fromScale` (stud-based, never `fromOffset`).

## 7. Result
`verify.ps1` PASS 582/582 (74 files). Default re-entry cooldown is 1.0s. PlotGround pivot sits on the top face, the ring is 0.06 thick at local Y=0.04, and terrain hits drop the ring, dummy root, post, and DummyAnchor onto the walk surface. Space/Touch Jump clear the move vector, face the pen gate, and drop the WASD sink. The camera follows the dummy root while training and returns to the living humanoid on exit. The upgrade board is a stud BillboardGui on `DummyUpgradeAnchor`. HUD `HatchEgg` sets `pendingSpawnUid` / `pendingSpawnSlot` before commit. `DummyExitOffsetRightStuds` stays at the confirmed value `-10` (local x = +2).

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-083.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
