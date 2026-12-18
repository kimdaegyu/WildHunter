# TASK-117: HUD Bottom-Left Visibility Fix, Skill Lock Overlay/Unlock FX+SFX & Training Dummy Exit Button

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Idle | HackAndSlash

## 1. Goal (1-2 sentences)
Fix the bug where closing the Equipment/FullSafe modal permanently hides the bottom-left HUD stats, upgrade locked `Skill1`/`Skill2` slots with a clear dark translucent overlay + centered `Lv.N` text, play a sparkling unlock effect + `SkillUnlock` SFX when Hunter Level unlocks them, and add an interactive `Exit` (`나가기`) button directly below the Training Dummy during auto-training.

## 2. Scope & Files
### Create / Modify
- `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau` *(fix `statsRoot.Visible` restoration when `FullSafeModalOpen` returns to `false`)*
- `src/ReplicatedStorage/Shared/Rules/DiabloHudRules.luau` *(pure Luau `detectSkillUnlockTransitions` helper)*
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/Components/DiabloHudBar.luau` *(dark translucent `LockOverlay` over `SkillIcon` with centered `Lv.N` text + `playSkillUnlockFx` sparkling tween burst)*
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau` *(matching `LockOverlay` + centered `Lv.N` on mobile touch `Skill1`/`Skill2` buttons; detect `false -> true` unlock transitions to trigger `playSkillUnlockFx` + mobile flash + `SoundManager.playCue("SkillUnlock")`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/LobbySignboardController.client.luau` *(add stud-scaled `BillboardGui` `Exit` / `나가기` button beneath the Training Dummy while `autoState.isTraining == true`)*
- `tests/unit/DiabloHudRules.spec.luau` *(unit tests for `detectSkillUnlockTransitions`)*

### Out of Scope (Do NOT touch)
- `LoadingScreen.client.luau`, `PreloadRules.luau`, `UiAssetPreloader.luau`, `EquipmentHudController.client.luau` (handled in `TASK-118`).
- Boss cutscenes, `DungeonRuntimeAdapter.luau`, `DungeonHudController.client.luau`, `BossPoseRules.luau` (handled in `TASK-119`).
- `PenModalView.luau`, `PenRosterController.client.luau`, `SkillTreeView.luau`.
- Server scripts, Excel `.xlsx`/`.txt`, `WildHunter.csv`, `LocalizationKeys.luau` (`LocalizationKeys.Dummy_Auto_ExitBtn` and SFX `SkillUnlock` are ALREADY pre-synced by Antigravity!).

## 3. Pre-Synced Assets & Keys (Do NOT re-edit CSV/XLSX)
- **Localization Keys**:
  - `LocalizationKeys.Equip_Req_Level` -> `"Lv.{level}"` (existing)
  - `LocalizationKeys.Dummy_Auto_ExitBtn` -> EN `"Exit"` / KO `"나가기"` *(already synced in `LocalizationKeys.luau`)*
- **Sound Cue**:
  - `"SkillUnlock"` (`SoundDataSheet` ID `37`, UI / Global2D — *already synced in `SoundDataSheet.txt`*)

## 4. Specification & Data Contracts

### 4.1 Fix Bottom-Left HUD Disappearing After Closing Equipment GUI (`IdleHudController.client.luau`)
- **Root Cause**: `render()` sets `statsRoot.Visible = false` when `player:GetAttribute("FullSafeModalOpen") == true`, but never sets `statsRoot.Visible = true` when `FullSafeModalOpen` becomes `false`!
- **Exact Fix** in `render()` (around lines 605–662):
  - Set `statsRoot.Visible = true` before the `FullSafeModalOpen` check.
  - Keep `if player:GetAttribute("FullSafeModalOpen") == true then statsRoot.Visible = false; carryBar.Visible = false; banner.Visible = false; friendRow.Visible = false end` at the bottom of `render()`.
  - Verify `friendRow.Visible` still respects `friendBonus.visible` when `FullSafeModalOpen ~= true`.

### 4.2 Pure Unlock Transition Detection (`DiabloHudRules.luau`)
Add exported type and pure function (zero Roblox globals):
```luau
export type SkillUnlockMap = {
	Skill1: boolean?,
	Skill2: boolean?,
}

function DiabloHudRules.detectSkillUnlockTransitions(
	prev: SkillUnlockMap?,
	nextState: SkillUnlockMap
): { DiabloSkillSlotId }
```
- **Rules & Edge Cases**:
  1. If `prev == nil` or `type(prev) ~= "table"` or `type(nextState) ~= "table"`, return `{}` (prevents false unlock bursts on initial join/load).
  2. Check `"Skill1"` first, then `"Skill2"` (deterministic order): append `slotId` **only** when `prev[slotId] == false and nextState[slotId] == true`.
  3. Transitions `nil -> true`, `true -> true`, `false -> false`, `true -> false` MUST return `{}` (never trigger).
  4. Never mutate `prev` or `nextState`.

### 4.3 Locked Skill Overlay & Unlock Sparkle FX (`DiabloHudBar.luau` & `CombatController.client.luau`)

#### A. PC / Gamepad Center Bar (`DiabloHudBar.luau`)
1. **Locked Overlay (`makeSkillSlot` & `setSkillSlot`)**:
   - Add `lockOverlay: Frame` to `SkillSlotView`:
     - `Name = "LockOverlay"`, `Size = UDim2.fromScale(1, 1)`, `BackgroundColor3 = color(COLORS.StrokeDark)` (`#090D16`), `BackgroundTransparency = 0.32`, `BorderSizePixel = 0`, `Active = false`, `Visible = false`, `ZIndex = 7`, `UITheme.applyCorner(lockOverlay, UIThemeTokens.CORNERS.inset)`, `Parent = button`.
   - Reparent `lock` (`LockTag`) inside `lockOverlay` at exact center:
     - `AnchorPoint = Vector2.new(0.5, 0.5)`, `Position = UDim2.fromScale(0.5, 0.5)`, `Size = UDim2.new(1, -6, 0, 28)`, `Font = Enum.Font.GothamBlack`, `TextColor3 = color(COLORS.AccentGold)`, `TextXAlignment = Enum.TextXAlignment.Center`, `TextYAlignment = Enum.TextYAlignment.Center`, `ZIndex = 8`, `ResponsiveCanvas.fitText(lock, 22, 10)`, `UITheme.applyStroke(lock, color(COLORS.StrokeDark), UIThemeTokens.STROKES.text, 0)`.
   - Add `slotScale: UIScale` (`Scale = 1`, `Parent = button`) for unlock punch animation.
   - In `applySlotStyle`: keep `view.face.BackgroundTransparency = 0` and `view.stroke.Transparency = 0` for locked slots so the skill icon remains clearly visible underneath the dark translucent `lockOverlay` (giving crisp contrast between locked vs. unlocked!).
   - In `setSkillSlot`:
     - When `snapshot.isUnlocked`: `view.lockOverlay.Visible = false`, `view.lock.Visible = false`.
     - When `not snapshot.isUnlocked`: `view.lockOverlay.Visible = true`, `view.lock.Visible = true`, `view.lock.Text = Localization.getText(LocalizationKeys.Equip_Req_Level, nil, { level = level })`.
2. **Unlock Sparkle Effect (`playSkillUnlockFx`)**:
   - Add to `DiabloHudBarHandle`:
     ```luau
     playSkillUnlockFx: (self: DiabloHudBarHandle, slotId: DiabloHudRules.DiabloSkillSlotId, reducedVfx: boolean?) -> (),
     ```
   - Implementation when called on a valid slot (`view = slots[slotId]`):
     - Immediately hide `view.lockOverlay.Visible = false` and `view.lock.Visible = false`.
     - **Slot Scale Punch**: tween `view.slotScale.Scale` `1 -> 1.18 -> 1` (`0.14s`, `Quad`, `Out`, reverses = true).
     - **Gold/White Flash Overlay**: spawn a transient `Frame` (`Size = UDim2.fromScale(1, 1)`, `BackgroundColor3 = color("#FEF08A")`, `BackgroundTransparency = 0.15`, `ZIndex = 10`, corner radius `inset`, `Parent = view.button`), tween `BackgroundTransparency -> 1` over `0.55s` (`Quad`, `Out`), then `Destroy()`.
     - **Border Glow Pulse**: set `view.stroke.Color = color("#FDE047")`, `view.stroke.Thickness = 4.5`; after `0.60s` (guarded by `if destroyed then return end`), restore `view.stroke.Color = color(COLORS.StrokeDark)` and `view.stroke.Thickness = UIThemeTokens.STROKES.outer` if `view.style ~= "full"`.
     - **Sparkle Burst** (skip particles when `reducedVfx == true`, keeping only flash + scale punch): spawn 6 diamond sparkle `Frame`s (`Size = 12×12`, `Rotation = 45`, `BackgroundColor3 = #FEF08A` / `#FFFFFF`, `ZIndex = 11`, `Parent = view.button`) radiating outward from `(0.5, 0.5)` by `32–42px` at evenly spaced angles (`60°` step), tweening `Position`, `Size -> 2×2`, and `BackgroundTransparency -> 1` over `0.58s`, then `Destroy()`.

#### B. Mobile Touch Buttons & Unlock Detection (`CombatController.client.luau`)
1. **Touch Button Lock Overlay (`Hud.attachTouchFeedback` & `Hud.paintTouchSlot`)**:
   - Extend `TouchSlotFeedback` with `lockOverlay: Frame` and `lockLabel: TextLabel`:
     - `lockOverlay`: `Name = "LockOverlay"`, `Size = UDim2.fromScale(1, 1)`, `BackgroundColor3 = C.DARK_COLOR`, `BackgroundTransparency = 0.32`, `BorderSizePixel = 0`, `Active = false`, `Visible = false`, `ZIndex = 8`, `UITheme.applyCorner(lockOverlay, UIThemeTokens.CORNERS.button)`, `Parent = handle.button`.
     - `lockLabel`: centered inside `lockOverlay` (`AnchorPoint(0.5, 0.5)`, `Position = UDim2.fromScale(0.5, 0.5)`, `Size = UDim2.new(1, -6, 0, 26)`, `GothamBlack`, `C.GOLD_COLOR`, `ResponsiveCanvas.fitText(lockLabel, 22, 8)`, `UITheme.applyStroke`, `ZIndex = 9`).
   - In `Hud.paintTouchSlot`:
     - When `not snapshot.isUnlocked`: `slot.lockOverlay.Visible = true`, `slot.lockLabel.Visible = true`, `slot.lockLabel.Text = Localization.getText(LocalizationKeys.Equip_Req_Level, player, { level = level })`.
     - When `snapshot.isUnlocked`: `slot.lockOverlay.Visible = false`, `slot.lockLabel.Visible = false`.
   - Suppress the old bottom-left `Hud.touchLockLabels` (`Hud.showLock(touchLocks.Skill1, nil)` / `nil`) so `Lv.N` is never shown twice on touch buttons.
   - Add `Hud.playTouchUnlockFx(slotId: string, reducedVfx: boolean)`: brief white-gold flash overlay (`0.55s`) + `glow` border pulse (`#FDE047`, `0.6s`) on `Hud.touchSlots[slotId]`.
2. **Unlock Transition Wiring (`CombatController.client.luau`)**:
   - Track `Hud.prevSkillUnlocks: DiabloHudRules.SkillUnlockMap? = nil`.
   - In `Hud.updateHud()` (and ensure `player:GetAttributeChangedSignal("Skill1Unlocked")` and `player:GetAttributeChangedSignal("Skill2Unlocked")` call `Hud.updateHud()` — check if already connected; if not, connect via `Hud.track`!):
     - Only initialize/advance `Hud.prevSkillUnlocks` once `type(player:GetAttribute("Skill1Unlocked")) == "boolean"` or `type(player:GetAttribute("Skill2Unlocked")) == "boolean"` (prevents false trigger before server sets attributes).
     - Build `nextUnlocks: DiabloHudRules.SkillUnlockMap = { Skill1 = skill1Lock == nil, Skill2 = skill2Lock == nil }`.
     - `local unlockedNow = DiabloHudRules.detectSkillUnlockTransitions(Hud.prevSkillUnlocks, nextUnlocks)`
     - `Hud.prevSkillUnlocks = nextUnlocks`
     - If `#unlockedNow > 0`:
       - Play `SoundManager.playCue("SkillUnlock")` once.
       - Read `reducedVfx = ClientSettingsStore.get().reducedVfx`.
       - For each `slotId` in `unlockedNow`: call `bar:playSkillUnlockFx(slotId, reducedVfx)` (when `bar ~= nil`) and `Hud.playTouchUnlockFx(slotId, reducedVfx)`.

### 4.4 Training Dummy Auto-Attack Exit Button (`LobbySignboardController.client.luau`)
- Create a stud-scaled 3D `BillboardGui` (`Name = "DummyAutoExitGui"`, `ResetOnSpawn = false`, `AlwaysOnTop = true`, `Active = true`, `MaxDistance = 80`, `Size = UDim2.fromScale(4.6, 1.5)`, `StudsOffsetWorldSpace = Vector3.new(0, -3.2, 0)`, `Enabled = false`, `Parent = playerGui`).
  - *Rule compliance*: MUST use `UDim2.fromScale(studsW, studsH)` — NEVER pixel `UDim2.fromOffset` on a `BillboardGui`!
- Inside `DummyAutoExitGui`, build a crisp Style 1 `Danger` button (`TextButton`, `Name = "ExitButton"`, `Size = UDim2.fromScale(1, 1)`, `UITheme.applyVerticalGradient(btn, danger.top, danger.mid, danger.bottom)`, `UITheme.applyCorner(btn, 12)`, `UITheme.applyStroke(btn, strokeDark, 3, 0)`, `Font = Enum.Font.GothamBlack`, `TextColor3 = Color3.new(1, 1, 1)`, `TextScaled = true`, `UITextSizeConstraint(Min=12, Max=36)`, `UITheme.applyStroke(btn, strokeDark, 2, 0)`, `Text = Localization.getText(LocalizationKeys.Dummy_Auto_ExitBtn)`).
- Wire `btn.Activated`: debounce `0.2s`, if `autoState.isTraining` then `SoundManager.playCue("UiClick")` and call `triggerExit()`.
- Visibility sync helper `syncDummyExitButton(dummyRoot: BasePart?)`:
  - Show (`dummyExitGui.Adornee = dummyRoot`, `dummyExitGui.Enabled = true`) **only** when `autoState.isTraining == true`, `dummyRoot ~= nil`, and `player:GetAttribute("FullSafeModalOpen") ~= true`.
  - Otherwise set `dummyExitGui.Enabled = false` and `dummyExitGui.Adornee = nil`.
  - Call `syncDummyExitButton` inside `Heartbeat`, `stopAutoTrain()`, `triggerExit()`, `FullSafeModalOpen` attribute listener, and destroy `dummyExitGui` in `cleanup()`.
  - Update `btn.Text` inside the existing `Localization.onChanged` callback.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/DiabloHudRules.spec.luau` verifies `detectSkillUnlockTransitions`:
  - `prev = nil`, `next = { Skill1 = true, Skill2 = true }` -> `{}`
  - `prev = { Skill1 = false, Skill2 = false }`, `next = { Skill1 = true, Skill2 = false }` -> `{ "Skill1" }`
  - `prev = { Skill1 = true, Skill2 = false }`, `next = { Skill1 = true, Skill2 = true }` -> `{ "Skill2" }`
  - `prev = { Skill1 = false, Skill2 = false }`, `next = { Skill1 = true, Skill2 = true }` -> `{ "Skill1", "Skill2" }`
  - `prev = { Skill1 = true, Skill2 = true }`, `next = { Skill1 = false, Skill2 = true }` -> `{}`
- [x] `IdleHudController.client.luau` restores `statsRoot.Visible = true` whenever `FullSafeModalOpen ~= true`.
- [x] `DummyAutoExitGui` uses stud-based `UDim2.fromScale(...)` (not `fromOffset`), uses `LocalizationKeys.Dummy_Auto_ExitBtn`, and hides when `FullSafeModalOpen == true` or training stops.
- [x] All modified client scripts stay under Luau's 200 local-register limit.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content-check + all `lune` tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/DiabloHudRules.luau`.

## 7. Implementation Note
- `render()` sets `statsRoot.Visible = true` before the `FullSafeModalOpen` hide. `friendRow` still follows `friendBonus.visible` unless that modal is open.
- `detectSkillUnlockTransitions` returns slots only for `false -> true`, Skill1 then Skill2, and returns `{}` when `prev` is nil or not a table.
- Locked Skill1/Skill2 icons keep a dark `LockOverlay` with centered `Lv.N`. A `false -> true` transition plays the sparkle (or flash-only when `reducedVfx`) and `SkillUnlock` once.
- Training Dummy `DummyAutoExitGui` is a stud-scaled billboard. `Exit` calls `triggerExit()` after a 0.2s debounce and hides when training stops or a full-safe modal is open.
- `verify.ps1`: `PASS 675/675 (78 files)`. `luau.compile` succeeded for the touched client scripts. Dummy auto-combo HUD state in `CombatController` was packed into one table so the script stays under 200 locals. Excel, `WildHunter.csv`, and `LocalizationKeys` were not changed. Studio play was not run.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-117.md and implement strictly within its Scope & Files and Data Contracts.
Summary of changes:
1) `IdleHudController.client.luau`: restore `statsRoot.Visible = true` in `render()` when `FullSafeModalOpen ~= true` so closing Equipment/FullSafe modals never leaves bottom-left HUD stats hidden.
2) `DiabloHudRules.luau` + `tests/unit/DiabloHudRules.spec.luau`: add pure `detectSkillUnlockTransitions(prev, nextState)` and unit tests.
3) `DiabloHudBar.luau` & `CombatController.client.luau`: add a dark translucent `LockOverlay` over locked `Skill1`/`Skill2` icons with centered `Lv.N` text (both PC bar and mobile touch buttons), and on `false -> true` unlock transitions remove the overlay + play sparkling flash/particles/glow FX + `SoundManager.playCue("SkillUnlock")` (already pre-synced).
4) `LobbySignboardController.client.luau`: add a stud-scaled `BillboardGui` `Exit` (`LocalizationKeys.Dummy_Auto_ExitBtn`, already pre-synced) button beneath the Training Dummy while auto-training that calls `triggerExit()`.
Do NOT touch LoadingScreen, PreloadRules, EquipmentHudController, boss/dungeon files, Excel sheets, or WildHunter.csv.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, confirm client scripts stay under 200 locals, and report changed files and test summary concisely.
```
