# TASK-196: Dungeon Entrance Behind-Back Camera Snap & Topbar Icon Controls

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (verify.ps1 exit 0; PASS 1036/1036 tests, 110 files)
- **Pillar**: HackAndSlash

## 1. Goal (1-2 sentences)
Snap the camera cleanly behind the player's back (facing north `-Z` down the dungeon path) upon entering or respawning in a dungeon floor, and replace the wide top-left dungeon text buttons (`Return to Lobby`, `Open Party` / `Party Open`) with compact circular icon buttons aligned immediately to the right of the Settings gear button in the Roblox Topbar.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau` *(pure helper for topbar icon slot positions right of Settings gear + pure behind-character camera computation)*
- `src/StarterPlayer/StarterPlayerScripts/Client/DungeonHudController.client.luau`
- `tests/unit/ResponsiveUiRules.spec.luau`

### Out of Scope (Do NOT touch)
- Do NOT modify `SettingsController.client.luau` (only match its exact Topbar geometry: `44×44` circular buttons inside `ScreenInsets.TopbarSafeInsets`, starting immediately right of `SettingsGear`).
- Do NOT touch `IdleHudController.client.luau`, `CombatController.client.luau`, `DungeonRuntimeAdapter.luau`, or `EnvironmentProfiles.luau`.
- Do NOT modify any localization CSV or atlas binary PNG files.

## 3. Reference (Optional — KDS Reuse)
- Settings Topbar layout reference: `src/StarterPlayer/StarterPlayerScripts/Client/SettingsController.client.luau` lines 65–195 (`WildHunterSettingsTopbar`, `ScreenInsets = Enum.ScreenInsets.TopbarSafeInsets`, `gearButton`: `44×44` circular button at `X = 8` when `AbsoluteSize.Y <= 96` or `math.max(inset.Min.X, 168) + 8` when full-height fallback, bottom offset `-2`).
- Lobby camera snap reference: `src/StarterPlayer/StarterPlayerScripts/Client/IdleHudController.client.luau` lines 895–945 (`snapLobbyCamera`: `focus = root + (0, 2.5, 0)`, `eye = focus - flat * 14 + (0, 6, 0)`, `lookAt(eye, focus + flat * 16)`).

## 4. Specification & Data Contracts
- **A. Pure Rules (`src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau`)**:
  ```luau
  export type TopbarIconPlacement = {
      x: number,
      y: number,
      size: number,
      anchorY: number, -- 1 when using TopbarSafeInsets compact strip (height <= 96), 0 on full-height fallback
  }

  export type BehindCameraPose = {
      eyeX: number,
      eyeY: number,
      eyeZ: number,
      targetX: number,
      targetY: number,
      targetZ: number,
  }

  -- Computes exact pixel placement for topbar circular icon slotIndex (0 = SettingsGear, 1 = ReturnLobby, 2 = PartyOpen)
  -- matching SettingsController's layoutGear() rules:
  --   buttonSize = 44, gap = 8, leftPad = 8, bottomPad = 2
  --   If screenHeight <= 96 (normal TopbarSafeInsets band):
  --     anchorY = 1, x = 8 + slotIndex * (44 + 8), y = -2
  --   Else (studio/fallback full height):
  --     anchorY = 0, baseX = math.max(insetMinX, 168) + 8, bottomY = if insetMaxY >= 44 then insetMaxY else 58
  --     x = baseX + slotIndex * (44 + 8), y = bottomY - 44 - 2
  function ResponsiveUiRules.computeTopbarIconPlacement(
      slotIndex: number,
      topbarHeight: number,
      insetMinX: number,
      insetMaxY: number
  ): TopbarIconPlacement

  -- Computes a behind-the-back 3rd-person camera pose from root position and horizontal facing vector (lookX, lookZ).
  -- If (lookX, lookZ) is degenerate/non-finite, defaults to north (0, -1).
  -- Default distanceBack = 14, heightUp = 6, focusUp = 2.5, lookAhead = 16.
  function ResponsiveUiRules.computeBehindCameraPose(
      rootX: number,
      rootY: number,
      rootZ: number,
      lookX: number,
      lookZ: number,
      distanceBack: number?,
      heightUp: number?
  ): BehindCameraPose
  ```
  - **Edge cases**:
    - Non-finite `slotIndex`, `topbarHeight`, `insetMinX`, `insetMaxY` must safely default (`slotIndex >= 0`, `topbarHeight = 58`, `insetMinX = 0`, `insetMaxY = 58`).
    - Non-finite or zero-length `(lookX, lookZ)` falls back to `(0, -1)` (dungeon north).
    - Non-finite `distanceBack` / `heightUp` falls back to `14` / `6`.

- **B. Item 4 — Dungeon Entrance & Respawn Behind-Back Camera Snap (`DungeonHudController.client.luau`)**:
  1. Watch `ActiveDungeonFloor` / `ActiveFloor` attribute changes (and initial state + `DungeonStateSync` floor transitions) AND `player.CharacterAdded` while inside a dungeon (`floor > 0`).
  2. Whenever entering a dungeon floor (`prevFloor == 0` -> `nextFloor > 0`, or switching floors `prevFloor ~= nextFloor and nextFloor > 0`) OR respawning inside a dungeon (`CharacterAdded` while `activeFloor > 0`):
     - Schedule a short retry loop (e.g., up to 15 steps at `0.1s` intervals, cancelled by a monotonic `cameraSnapSeq` counter or script cleanup) that waits until:
       - `player.Character` and `HumanoidRootPart` exist,
       - `player:GetAttribute("InputLockedByCutscene") ~= true` and `camera.CameraType == Enum.CameraType.Custom`,
       - For dungeon entry from lobby, confirm the server has finished teleporting the character (e.g., wait 1–2 frames or until `rootPart.Position.Y` / position moves from the pre-enter lobby position, or immediately after `0.15s` if already teleported).
     - Compute behind-back camera pose via `ResponsiveUiRules.computeBehindCameraPose(root.Position.X, root.Position.Y, root.Position.Z, look.X, look.Z)` (using `root.CFrame.LookVector`; note server spawns dungeon players via `placeFacingNorth` facing `(0, 0, -1)`).
     - Apply `camera.CFrame = CFrame.lookAt(Vector3.new(pose.eyeX, pose.eyeY, pose.eyeZ), Vector3.new(pose.targetX, pose.targetY, pose.targetZ))` once per transition/respawn so the player can freely orbit afterward without fighting the camera.
  3. Clean up / cancel any pending snap on leave floor or script destroy.

- **C. Item 12 — Dungeon Topbar Icon Buttons Right of Settings (`DungeonHudController.client.luau`)**:
  1. Remove the large text `menuButton`, `openPartyButton`, and `partyOpenBadge` from the main canvas top-left (`placeDungeonTop()`), and create a dedicated `ScreenGui` named `"WildHunterDungeonTopbar"` on `playerGui` with:
     - `ScreenInsets = Enum.ScreenInsets.TopbarSafeInsets`
     - `ResetOnSpawn = false`, `ZIndexBehavior = Enum.ZIndexBehavior.Sibling`, `DisplayOrder = 26`
     - Destroy any existing `"WildHunterDungeonTopbar"` before creating (matching `SettingsController.client.luau`).
  2. Place 2 circular `44×44` icon buttons directly to the right of `SettingsGear` (`slotIndex = 1` and `slotIndex = 2` via `ResponsiveUiRules.computeTopbarIconPlacement`):
     - **Slot 1 (`ReturnLobbyButton`)**:
       - Visible ONLY when `inDungeon == true` (and hidden when `FullSafeModalOpen == true` or `FullSafeModalOwner == "Cutscene"`).
       - Visual style: circular dark badge (`Color3.fromRGB(15, 20, 30)`, `BackgroundTransparency = 0.15`, full `UICorner(1, 0)`, crimson/coral accent stroke to signal exit/leave) with a crisp vector/procedural **Exit / Home Portal** icon emblem inside (e.g., door frame + outward arrow, `Active = false`, white/coral).
       - Hover/press transparency feedback matching `SettingsGear` (`0` hover / `0.35` press / `0.15` idle) + compact floating tooltip pill directly below the button on hover showing localized `LocalizationKeys.Dungeon_LeaveFloor_Btn` ("Return to Lobby" / "로비로 귀환").
       - On click: `SoundManager.playCue("UiClick")` and `actionRemote:FireServer("LeaveFloor", {})`.
     - **Slot 2 (`PartyOpenButton` / `PartyOpenStatusIcon`)**:
       - Visible when `showOpen` (`canOpenToParty == true`) OR `showBadge` (`instanceEntryMode == "Party"`), hidden when `not inDungeon` or `FullSafeModalOpen == true` or `FullSafeModalOwner == "Cutscene"`.
       - Visual style: matching `44×44` circular button with a crisp vector/procedural **Party / Two-People** icon emblem inside (`HudIconUtil.applyIcon` with `HudIconUtil.Ids.FriendBonus` OR a clean procedural 2-person group emblem + small emerald dot/ring when already open!).
         - **State `showOpen` (clickable to open party)**: Amber/Gold border stroke, clickable -> `SoundManager.playCue("UiClick")` + `actionRemote:FireServer("OpenToParty", {})`, tooltip shows `LocalizationKeys.Dungeon_OpenParty_Btn`.
         - **State `showBadge and not showOpen` (already open to party)**: Emerald glow stroke (`AccentEmerald`) + small emerald active badge dot on corner, `AutoButtonColor = false` / non-triggering, tooltip shows `LocalizationKeys.Dungeon_PartyOpen_Badge`.
  3. Relayout both slots whenever `topbarGui:GetPropertyChangedSignal("AbsoluteSize")` or `GuiService:GetPropertyChangedSignal("TopbarInset")` fires, and disconnect all connections + destroy `topbarGui` on cleanup.
  4. Never overlap Roblox core topbar controls, `SettingsGear` (`slotIndex = 0`), or the boss HP panel.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] Unit tests in `tests/unit/ResponsiveUiRules.spec.luau` cover:
  - `ResponsiveUiRules.computeTopbarIconPlacement` for slots `0, 1, 2` in both TopbarSafeInsets compact mode (`height <= 96`) and full-height fallback (`height > 96`), confirming non-overlapping spacing (`slot1.x == slot0.x + 52`, `slot2.x == slot1.x + 52`) and NaN/negative guards.
  - `ResponsiveUiRules.computeBehindCameraPose` for north `(0, -1)`, east `(1, 0)`, diagonal, zero-vector fallback, and NaN/Inf inputs, verifying eye is behind facing vector and target is ahead.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-196.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter ResponsiveUi -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-196.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
