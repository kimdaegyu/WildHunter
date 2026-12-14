# TASK-059: Space Jump, LeftShift Dodge, Bidirectional Air-Lock & Ergonomic Mobile Touch Pad

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: BossAction

## 1. Goal (1-2 sentences)
Separate PC Jump (`Space`) from Dodge (`LeftShift`) with a strict bidirectional air-lock (no attacks/skills/dodge while airborne, no jumping during active combat/CC frames), and redesign the mobile Bottom-Right `TouchCombatPad` into an ergonomic two-hand right-thumb radial arc containing a dedicated `Jump` button while suppressing Roblox's duplicate default `TouchJumpButton`.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau`
- `tests/unit/ResponsiveUiRules.spec.luau`

### Out of Scope (Do NOT touch)
- `CombatActionFSM.luau`, `CombatSessionDomain.luau`, `CombatTableLoader.luau` (covered by `TASK-060`).
- `CombatRuntimeAdapter.luau`, `VfxManager.luau`, `FieldMobDomain.luau` (`TASK-061`, `TASK-062`).
- `DungeonLayoutRules.luau` / Boss jump-dodgeable height checks (future boss pattern ticket).
- Any `.xlsx` / `.csv` files (`docs/GDD.md`, `docs/UI_GUIDELINES.md`, and `Combat.Jump.Btn` are already synced).

## 3. Reference (Optional — KDS Reuse)
- None required; builds directly on `ResponsiveUiRules` and `CombatController.client.luau`.

## 4. Specification & Data Contracts

### 4.1 Pure Responsive Touch Layout (`ResponsiveUiRules.luau`)
Update `LOBBY_HUD` / `COMBAT_HUD` bottom-right metrics so all 7 ergonomic right-thumb buttons fit inside `mobileJumpZone` with `>= 12px` gutters and `Y >= 0.66`:
```luau
-- In ResponsiveUiRules.LOBBY_HUD:
mobileJumpWidth = 440,
mobileJumpHeight = 356,

-- In ResponsiveUiRules.COMBAT_HUD:
touchPadWidth = 400,
touchPadHeight = 330,
touchPadMarginX = 20,
touchPadMarginY = 18,
```

Export new types and pure function in `ResponsiveUiRules`:
```luau
export type MobileTouchButtonLayout = {
	attack: Rect,
	jump: Rect,
	dodge: Rect,
	skill1: Rect,
	skill2: Rect,
	special: Rect,
	tackle: Rect,
}

-- Returns all 7 right-thumb radial-arc buttons in virtual canvas coordinates,
-- positioned relative to the provided touchPad Rect (expected 400 x 330).
-- Every button is anchored bottom-right inside touchPad:
--   attack  (116x116): right -12,  bottom -12  -> local x [272..388], y [202..318]
--   jump    ( 86x 86): right -14,  bottom -144 -> local x [300..386], y [100..186]
--   special ( 82x 82): right -18,  bottom -242 -> local x [300..382], y [  6.. 88]
--   dodge   ( 86x 86): right -144, bottom -14  -> local x [170..256], y [230..316]
--   skill1  ( 76x 76): right -140, bottom -122 -> local x [184..260], y [132..208]
--   skill2  ( 76x 76): right -118, bottom -218 -> local x [206..282], y [ 36..112]
--   tackle  ( 72x 72): right -246, bottom -16  -> local x [ 82..154], y [242..314]
function ResponsiveUiRules.computeMobileTouchButtons(touchPad: Rect): MobileTouchButtonLayout
```

### 4.2 PC Input Rebinding (`CombatController.client.luau`)
1. Change `ContextActionService:BindActionAtPriority("WildHunterCombatDodge", ...)` from `Enum.KeyCode.Space` to `Enum.KeyCode.LeftShift`.
2. Remove the `DummyAutoTraining` pass-through branch on `WildHunterCombatDodge` (since `Space` is now natively passed through to Roblox Jump and `LobbySignboardController`'s `WildHunterDummyAutoExit`!). Guard `WildHunterCombatDodge` against `DummyAutoTraining == true` by returning `Enum.ContextActionResult.Pass` if training (so LeftShift does not roll while snapped to dummy), and against `UserInputService:GetFocusedTextBox() ~= nil`.
3. Update the PC keybind badge on `chargeLabel` (`Hud.addBadge(chargeLabel, "Shift")` instead of `"Space"`).

### 4.3 Bidirectional Air-Lock (`CombatController.client.luau`)
1. Helper `isAirborne(humanoid: Humanoid?, rootPart: BasePart?): boolean`:
   - Returns `false` if `humanoid == nil`.
   - Returns `true` if `humanoid:GetState() == Enum.HumanoidStateType.Jumping` or `humanoid:GetState() == Enum.HumanoidStateType.Freefall`.
   - Also returns `true` if `humanoid.FloorMaterial == Enum.Material.Air` and `rootPart ~= nil` and `math.abs(rootPart.AssemblyLinearVelocity.Y) > 1.5`.
2. **Airborne -> Block Combat Actions**:
   - In `beginAttack`, `submit` (for any input except `"ChargeCancel"`), and `submitDodge`: if `isAirborne(humanoid, rootPart)` is `true`, ignore the input immediately (do not enter attack/charge/dodge or buffer it).
   - If the player was holding LMB (`attackHeld`) and somehow becomes airborne before charging starts, clear `attackHeld = false`, `chargeArmed = false`, `heldInput = nil`.
3. **Combat / CC -> Block Jumping (Anti Jump-Cancel)**:
   - Track a local `jumpLocked: boolean` flag (reset on `CharacterAdded` and `cleanup()`).
   - In `RenderStepped` (inside `applyMovement` / CC block):
     - `shouldLockJump = (fsmState.phase ~= "Idle") or (ccState.phase ~= "None") or hitstopActive`
     - When `shouldLockJump` is `true`, call `humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)` and set `humanoid.Jump = false`.
     - When `shouldLockJump` transitions back to `false`, re-enable `humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)`.
   - On `cleanup()`, re-enable `Jumping` on the current `Humanoid` if present.
   - Carrying a Capture Cage (`CarryingCage == true`) while `Idle` still allows normal jumping in the Lobby.

### 4.4 Mobile Two-Hand Touch Pad & Duplicate Jump Button Suppression (`CombatController.client.luau`)
1. Position all 7 buttons (`Attack`, `Jump`, `Special`, `Dodge`, `Skill1`, `Skill2`, `Tackle`) inside `touchPad` using the exact offsets from `ResponsiveUiRules.computeMobileTouchButtons` (so the runtime pad matches the Lune-verified layout 1:1).
2. `Jump` button uses `LocalizationKeys.Combat_Jump_Btn` (`"Jump"` / `"점프"`), variant `"Primary"`, and on tap:
   - If `player:GetAttribute("DummyAutoTraining") == true`, fire `IdleAction` remote (`"ExitDummyTrain"`) or trigger the existing `DummyAutoTraining` exit cleanly (find `Remotes.IdleAction` safely if present; otherwise no-op safely).
   - Otherwise, if `fsmState.phase == "Idle" and ccState.phase == "None" and not hitstopActive and not isAirborne(humanoid, rootPart)` and `humanoid ~= nil and humanoid.Health > 0`, set `humanoid.Jump = true`.
3. **Hide Roblox Default TouchJumpButton when Touch pad is active**:
   - Helper `syncDefaultTouchJump(hideDefault: boolean)`: checks `playerGui:FindFirstChild("TouchGui")` -> `TouchControlFrame` -> `JumpButton` (`GuiObject`) and sets `JumpButton.Visible = not hideDefault`.
   - Call when `InputMode` changes (`hideDefault = (mode == "Touch")`), once on startup, and hook `playerGui.ChildAdded` (tracked in `connections`) in case `TouchGui` mounts lazily. Restore `JumpButton.Visible = true` on `cleanup()`.

### 4.5 Edge Cases
- Rapidly tapping `Space` during `Normal1..3`, `Charge1..3`, `Skill1/2`, `Special`, `Dodge`, or `Launched`/`KnockedDown` CC MUST NOT jump or cancel recovery.
- Pressing `LMB`, `Q`, `E`, `R`, `C`, or `LeftShift` mid-jump MUST NOT start an attack/skill/dodge or leave `attackHeld` stuck `true` after landing.
- All 10 devices in `ResponsiveUiRules.spec.luau` (Phone SE/15/Android 20:9, iPad 4:3, Windowed 960x540/800x600/700x700, 1080p/1440p/4K) MUST pass zero-overlap checks across `touchPad`, `mobileJumpZone`, `bottomHotbar`, `rightActionRail`, and all 7 touch buttons with `>= 12px` inter-button clearance.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `ResponsiveUiRules.spec.luau` verifies `computeMobileTouchButtons` across all 10 `DEVICES`: every button is strictly inside `touchPad`, `touchPad` is strictly inside `mobileJumpZone` (`Y >= 0.66`), zero overlap with `bottomHotbar` / `rightActionRail` / every other HUD zone, and minimum `>= 12px` clearance between every pair of touch buttons.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content check + all Lune tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-059.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 7. Result
- `verify.ps1` PASS `479/479` (67 files).
- PC Jump stays on `Space`; Dodge is `LeftShift`. Airborne blocks attacks/skills/dodge; combat/CC/hitstop disables `Humanoid` jumping.
- Mobile `TouchCombatPad` is the 7-button radial arc from `computeMobileTouchButtons`, including a localized `Jump` button, and hides Roblox `TouchJumpButton` in Touch mode.
- Changed files: `ResponsiveUiRules.luau`, `CombatController.client.luau`, `ResponsiveUiRules.spec.luau`.
