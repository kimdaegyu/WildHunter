# TASK-085: Overhead 3D Dummy Signboard, R15 Dummy Hit-Spin Fix, Sheath Angle & Auto-Train Weapon Grip

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Idle

## 1. Goal (1-2 sentences)
Replace the distance-distorted `BillboardGui` above the Training Dummy with a rectangular 3D `Part` + fixed-size 3-line non-wrapping `SurfaceGui` matching `PenUpgradeSign`, fix the R15 Training Dummy hit-spin animation so it visibly rotates on every hit, tilt `WeaponSheath` closer to horizontal so Greatswords never clip underground, and automatically draw the player's weapon into their hand during Lobby dummy auto-training (restoring hand/back state on exit).

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/LobbyLayoutRules.luau`
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
- `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/LobbySignboardController.client.luau`
- `tests/unit/LobbyLayoutRules.spec.luau`

### Out of Scope (Do NOT touch)
- `ConstDataSheet.xlsx`, `WildHunter.csv`, `DataConfig.luau`, or `PenWorldController.client.luau`.
- `DummyReactionRules.luau` curve math (keep existing 3-stage curves; fix how the adapter applies them to `Motor6D`).
- Combat damage formulas, hitboxes, or dungeon systems.

## 3. Reference (Optional — KDS Reuse)
- Match `PenUpgradeSign` 3D board + `makeSurfaceSignboard` pattern in `LobbyWhiteboxAdapter.luau` and `LobbySignboardController.client.luau`.

## 4. Specification & Data Contracts

### 4.1 3D Rectangular Overhead `DummyUpgradeSign` (`LobbyWhiteboxAdapter.luau` + `LobbySignboardController.client.luau`)
**Root Cause**: `makeDummyUpgradeBillboard` placed fixed-pixel children (`242px` tall) inside a stud-scaled `BillboardGui`, causing severe font scaling distortion and line wrapping as camera distance changed, with no 3D board backing.
1. **3D Overhead Sign Part (`LobbyWhiteboxAdapter.luau`)**:
   - In `buildWhiteboxTemplate`, create an anchored, non-collidable rectangular `Part` named `DummyUpgradeSign` floating **above the Training Dummy's head** (NO ground `DummyUpgradePost`):
     - `size = Vector3.new(6.8, 4.0, 0.45)` (matches `PenUpgradeSign` visual proportions)
     - `cframe = CFrame.new(lateral, 8.6, -config.dummyOffset)` (bottom at `Y = 6.6` — well above the `5.2`-stud dummy head, orbiting character/greatsword, and mastery popup)
     - `color = Color3.fromRGB(20, 27, 45)`, `material = Enum.Material.SmoothPlastic`, `canCollide = false`
     - Attach `"DummyUpgradeSign"` Attachment at `(0, 0, 0)`.
   - In `placePlot`, when `hasTerrainFloor == true` and the dummy/ring are shifted by `deltaY` to match `surfaceY`, **also shift `DummyUpgradeSign` by `deltaY`** so its clearance above the dummy stays constant regardless of terrain height.
2. **Fixed-Size 3-Line Single-Line-Per-Row `SurfaceGui` (`LobbySignboardController.client.luau`)**:
   - Remove `makeDummyUpgradeBillboard()` and `makeVisitorDummyBillboard()`; use the unified **`SurfaceGui`** factory (`makeSurfaceSignboard` / `makeVisitorSurfaceSignboard`) for **both** `PenUpgradeSign` and `DummyUpgradeSign`!
   - `SurfaceGui` settings:
     - `Face = Enum.NormalId.Front` (faces the plaza identically to `PenUpgradeSign`)
     - `SizingMode = Enum.SurfaceGuiSizingMode.FixedSize`
     - `CanvasSize = Vector2.new(560, 320)` (wide horizontal aspect so Korean/English titles never wrap)
     - `MaxDistance = 200`, `LightInfluence = 0`
   - Strict 3-line non-wrapping layout (applies to both `PenUpgradeSign` and `DummyUpgradeSign`):
     - `UIPadding`: Top/Bottom `18`, Left/Right `22` (usable width `516px`).
     - `UIListLayout`: Vertical, Center/Center, `Padding = 12`.
     - Row 1 (`Title`): `Size = UDim2.new(1, 0, 0, 48)`, `TextScaled = true`, `TextWrapped = false`, `MaxTextSize = 36`, `MinTextSize = 14`, `TextTruncate = Enum.TextTruncate.AtEnd`.
     - Row 2 (`LevelLabel`): `Size = UDim2.new(1, 0, 0, 44)`, `TextScaled = true`, `TextWrapped = false`, `MaxTextSize = 34`, `MinTextSize = 12`, `TextTruncate = Enum.TextTruncate.AtEnd`.
     - Row 3 (`UpgradeButton`): `Size = UDim2.new(1, 0, 0, 84)`, `TextScaled = true`, `TextWrapped = false`, `MaxTextSize = 34`, `MinTextSize = 12`, `TextTruncate = Enum.TextTruncate.AtEnd`.
   - Visitor (other players' owned plots) `DummyUpgradeSign` & `PenUpgradeSign` also use `SurfaceGui` (`CanvasSize = Vector2.new(560, 260)`, `MaxDistance = 200`, `Active = false`, `TextWrapped = false`, 2 non-wrapping lines: Title + `Lv.{level}`).
   - Adjust `+X` mastery popup spawn to `dummyRoot.Position + Vector3.new(0, 1.4, 0)` rising `+1.4` studs so it stays cleanly below the `Y = 6.6` bottom edge of `DummyUpgradeSign`.

### 4.2 Fix R15 Training Dummy Hit-Spin Animation (`LobbySignboardController.client.luau`)
**Root Causes**:
1. `applyDummyPose` wrote `motor.Transform` inside `RunService.Heartbeat`, where the dummy's `Animator` overwrote `motor.Transform` back to `CFrame.identity` before rendering.
2. `animTarget:FindFirstChild(joint.name, true)` could match non-`Motor6D` Attachments/Parts in `generate_avatar` R15 rigs and silently skip the real `Motor6D`.

**Fix**:
1. Build a cached `Motor6D` lookup per `animTarget` Model by iterating `animTarget:GetDescendants()` and collecting ONLY instances where `desc:IsA("Motor6D")` matching `"Root"`, `"Waist"`, `"Neck"`, `"LeftShoulder"`, `"RightShoulder"`:
   - Store `{ motor = desc, baseC0 = desc.C0 }` on first sight (keyed weakly or cleared whenever `animTarget` changes / is destroyed).
   - Restore `entry.motor.C0 = entry.baseC0` cleanly whenever `animTarget` swaps or `reactionUsesClip == true`.
2. When `reactionUsesClip == false` (procedural 3-stage spin):
   - Apply joint rotation to **`entry.motor.C0 = entry.baseC0 * CFrame.Angles(math.rad(euler.pitch), math.rad(euler.yaw), math.rad(euler.roll))`** (NOT `motor.Transform`, so `Animator` can never overwrite it!).
   - Also keep a fallback if an authored `DummyPrefabVisual` has **zero** matching `Motor6D`s (static mesh fallback): rotate `animTarget:PivotTo(basePivot * CFrame.Angles(math.rad(pose.upperTorso.pitch), math.rad(pose.lowerTorso.yaw), 0))` so even an unrigged mesh visibly spins on hit!
3. Run `stepDummyReaction(dt)` on `RunService.RenderStepped` (instead of `Heartbeat`) for smooth frame-locked visual response.

### 4.3 More Horizontal `WeaponSheath` Back Rotation (`CombatRuntimeAdapter.luau`)
**Root Cause**: `WeaponSheath` on `UpperTorso` used `CFrame.new(0.75, 0.95, 0.9) * CFrame.Angles(0, 0, math.rad(145))` (`35°` off vertical), causing long Greatsword blades (`+Y` mesh axis) to plunge below ground (`Y < 0`).
1. Update `WeaponSheath` default CFrame in `CombatRuntimeAdapter.luau` (`ensureVisual`) to:
   ```luau
   CFrame.new(0.85, 0.72, 0.72) * CFrame.Angles(0, 0, math.rad(112))
   ```
   (`22°` below horizontal across the upper back — blade tip stays ~`1.4+` studs above ground while looking natural across the back).

### 4.4 Auto-Draw Weapon During Lobby Dummy Auto-Train & Restore on Exit (`LobbyLayoutRules.luau`, `IdleLoopAdapter.luau`, `CombatRuntimeAdapter.luau`, `LobbySignboardController.client.luau`)
1. **Pure Rule (`LobbyLayoutRules.luau`)**:
   ```luau
   function LobbyLayoutRules.shouldGripWeapon(
   	pvpEnabled: boolean,
   	isAttacking: boolean,
   	isDummyAutoTraining: boolean,
   	carryingCage: boolean
   ): boolean
   ```
   - Returns `false` if `carryingCage == true`.
   - Otherwise returns `pvpEnabled == true or isAttacking == true or isDummyAutoTraining == true`.
   - Keep `LobbyLayoutRules.getWeaponAttachmentName(gripping: boolean): "WeaponGrip" | "WeaponSheath"` unchanged.
2. **Server State Sync (`IdleLoopAdapter.luau`)**:
   - Add `dummyAutoTraining: boolean` to `Session` (default `false`) and to exported `CombatBridge`.
   - Add `"SetDummyAutoTrain"` to `RequestGate.Actions` (`0.15s` cooldown).
   - Handle `action == "SetDummyAutoTrain"` in `applyRemote`:
     - Read `active = payload.active == true`.
     - If `active == true`: validate player is not carrying a cage and is within `(autoRadius + 4)` studs of their own `TrainingDummy`; if valid, set `session.dummyAutoTraining = true`.
     - If `active == false`: set `session.dummyAutoTraining = false`.
   - Also set `session.dummyAutoTraining = true` when `hitDummy(..., autoTrain == true)` succeeds, and force `session.dummyAutoTraining = false` on:
     - `action == "ExitDummyTrain"`
     - `carryingCage ~= nil` (in `commitProfile`)
     - Character respawn (`CharacterAdded`) / `finalize`
   - Expose `IdleLoopAdapter.clearDummyAutoTraining(userId: number)` (optional helper called if player enters a dungeon).
3. **Weapon Attachment Update (`CombatRuntimeAdapter.luau`)**:
   - In `refreshWeaponVisual(player, now)`:
     ```luau
     local gripping = LobbyLayoutRules.shouldGripWeapon(
     	bridge.pvpEnabled,
     	(attackUntil[player.UserId] or 0) > now,
     	bridge.dummyAutoTraining == true,
     	IdleLoopAdapter.isCarryingCage(player.UserId)
     )
     ```
   - When auto-train starts -> weapon moves to `WeaponGrip` (hand). When auto-train ends -> weapon automatically stays in `WeaponGrip` if `pvpEnabled == true` (or active manual attack), or returns to `WeaponSheath` (back) if `pvpEnabled == false`!
4. **Client Notification (`LobbySignboardController.client.luau`)**:
   - Track `lastReportedAutoTrain: boolean = false`.
   - Whenever `autoState.isTraining ~= lastReportedAutoTrain`:
     - Update `lastReportedAutoTrain = autoState.isTraining` and fire `actionEvent:FireServer("SetDummyAutoTrain", { active = autoState.isTraining })`.
   - In `triggerExit()` / `stopAutoTrain()` / `cleanup()`, if `lastReportedAutoTrain == true`, set `lastReportedAutoTrain = false` and fire `actionEvent:FireServer("SetDummyAutoTrain", { active = false })` (note `ExitDummyTrain` also clears it server-side as a belt-and-suspenders guard).

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/LobbyLayoutRules.spec.luau` verifies `LobbyLayoutRules.shouldGripWeapon` across all combinations (carrying cage overrides to `false`; PVP OFF + auto-train ON -> `true`; PVP OFF + auto-train OFF -> `false`; PVP ON + auto-train OFF -> `true`).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + Excel/Localization checks + `lune`).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 7. Result
`verify.ps1` PASS 583/583 (74 files). Dummy upgrade board is a 6.8×4×0.45 part with a fixed 560×320 `SurfaceGui` (visitors 560×260). Hit-spin writes `Motor6D.C0` on `RenderStepped`, and an unrigged `DummyPrefabVisual` pivots. `WeaponSheath` sits at `(0.85, 0.72, 0.72)` / `112°`. Auto-train draws the weapon via `shouldGripWeapon` and clears on exit, cage carry, respawn, and session end. Localization stays `382` keys. DataStore schema is unchanged.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-085.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```
