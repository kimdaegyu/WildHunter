# TASK-245: Fix Modal Header Icon Overlap & Central Lobby Portal Crystal/Pedestal Colliders

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (1153/1153 tests)
- **Pillar**: Infra
- **Depends On**: `TASK-242`

## 1. Goal (1-2 sentences)
Fix two visual/gameplay issues found in Studio playtesting: (1) modal protruding 3D header icons dropping down onto the first line of modal body text (`EQUIPPED 14-SLOT BOARD`, `Used: 78`, `DEPLOYED BEASTS`, `INCUBATING IN GYM`) due to a `DeviceSafeInsets` vs `GetGuiInset()` Y-offset bug in `UITheme.luau`, and (2) players walking straight through the remodeled `Env_Lobby_BluePortalFountain` central ice crystal and 8 outer crystal pedestals in the 1F Lobby.

## 2. Scope & Files
### Create / Modify
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/UITheme.luau` (fix `clampHeaderIcon` positioning so the protruding icon stays vertically centered on `header` and never drops onto the modal body)
- `src/ServerScriptService/Server/Adapters/SceneryCollider.luau` (raise `MAX_BOXES` from `3` to `12` so multi-pedestal landmarks like `Env_Lobby_BluePortalFountain` attach all collider boxes)
- `src/ReplicatedStorage/Shared/Config/EnvironmentProfiles.luau` (replace `Env_Lobby_BluePortalFountain`'s 3 partial floating boxes with measured grounded colliders for the 1 central crystal spire + all 8 outer crystal pedestals)
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` (raise `EnterDungeonPrompt.MaxActivationDistance` from `18` to `26` so players can interact from the outer rim as well as inside the blue pool)
- `tests/unit/EnvironmentProfiles.spec.luau` (update `Env_Lobby_BluePortalFountain` clearance test for the 1 central crystal + 8 outer pedestals while keeping `Env_PortalAltar` unchanged)
- `tests/unit/SceneryBoxRules.spec.luau` (update `Env_Lobby_BluePortalFountain` box-count and walkable-ring clearance assertions)

### Out of Scope (Do NOT touch)
- `ResponsiveUiRules.luau` modal dimensions or `EquipmentHudController` / `PenModalView` / `ModalShell` body layouts
- Other Lobby scenery models (`Env_GymBannerPost`, `Env_BrazierPillar`, `Env_Lobby_GuildPavilion`, `LobbyGarden` — verified already collidable in Studio)
- `ServerStorage/Prefabs/*` or `default.project.json`

## 3. Reference (Optional — KDS Reuse)
- Studio Edit-mode measurement of `ServerStorage.Prefabs.Environment.Env_Lobby_BluePortalFountain`:
  - `Pivot = (0, 0, 0)`, `BBoxSize = (45.0, 9.7, 45.0)`
  - Center crystal `WH06_66EEFFIce`: `RelPos = (0, 4.95, 0)`, `Size = (3.98, 9.50, 4.60)`
  - Outer rim + 8 octagonal crystal pedestals (`WH04_29DFFFNeon`, `WH03_FFC343Metal`, `WH01_475889`): radius `~18.8` studs, height `~6.8` studs

## 4. Specification & Data Contracts

### 4.1 Fix Modal Header Icon Alignment (`UITheme.luau`)
- **Root Cause**: `window` lives inside `ResponsiveCanvas` (`ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets`), so `window.AbsolutePosition.Y` is already below Roblox TopBar (`~20px`), whereas `GuiService:GetGuiInset().Y` is `~58px`. Subtracting `insetY - window.AbsolutePosition.Y` pushed `minLocalY` down ~70–90 design px onto the modal body!
- **Fix in `clampHeaderIcon(icon: ImageLabel, window: GuiObject, header: GuiObject)`**:
  1. Remove the faulty `GuiService:GetGuiInset().Y - window.AbsolutePosition.Y` downward push.
  2. Size the icon to `72 × 72` (`HEADER_ICON_SIZE = 72`, `Rotation = -6`), centered vertically on `header`:
     ```luau
     local headerTop = header.Position.Y.Offset
     local headerH = if header.Size.Y.Offset > 0 then header.Size.Y.Offset else 72
     local headerMidY = headerTop + headerH * 0.5
     icon.Size = UDim2.fromOffset(HEADER_ICON_SIZE, HEADER_ICON_SIZE)
     icon.Rotation = -6
     icon.AnchorPoint = Vector2.new(0.22, 0.5)
     icon.Position = UDim2.fromOffset(14, headerMidY)
     ```
  3. Re-run `clampHeaderIcon(icon, window, header)` on `header:GetPropertyChangedSignal("Size")` and `header:GetPropertyChangedSignal("Position")` (in addition to `window` resize), ensuring the icon sits cleanly inside the `68px` left-shifted space of the colored header bar — protruding slightly past the left border without ever touching the TopBar above or the first body row below.

### 4.2 Fix `Env_Lobby_BluePortalFountain` Colliders & Portal Prompt
1. **`SceneryCollider.luau`**:
   - Change `local MAX_BOXES = 3` -> `local MAX_BOXES = 12`.
2. **`EnvironmentProfiles.luau`**:
   - Update `Env_Lobby_BluePortalFountain` to 9 grounded solid boxes (1 central crystal spire + 8 outer crystal pedestals at radius `18.8`, every `45°`):
     ```luau
     local function fountainPedestals(): Profile
         local boxes: { Box } = {
             -- Central giant ice crystal spire (WH06_66EEFFIce + glowing crystal base)
             box(0, 4.75, 0, 7.6, 9.5, 7.6),
         }
         local radius = 18.8
         for i = 0, 7 do
             local angle = i * (math.pi / 4)
             local x = math.cos(angle) * radius
             local z = math.sin(angle) * radius
             table.insert(boxes, box(x, 3.4, z, 4.2, 6.8, 4.2, -angle))
         end
         return { boxes = boxes }
     end
     ```
   - Assign `Env_Lobby_BluePortalFountain = fountainPedestals()`.
   - Note: Between each pedestal (`45°` apart at `r = 18.8`), a `~10.2`-stud wide walkable entrance remains open on all 8 sides so players can smoothly walk onto the glowing blue water ring (`r = 5..15`) while solidly colliding with the central crystal spire and every single pedestal.
3. **`DungeonRuntimeAdapter.luau`**:
   - In `attachPortal`, update `prompt.MaxActivationDistance = 26` (was `18`) so `[E] Enter Dungeon` activates cleanly both from outside the outer stone rim (`r ≈ 22.5`) and inside the blue pool.
4. **Unit Tests**:
   - `tests/unit/EnvironmentProfiles.spec.luau`:
     - Keep `Env_PortalAltar` radius-16 check as-is.
     - For `Env_Lobby_BluePortalFountain`, assert `#boxes == 9`, `boxes[1]` is the centered crystal (`x == 0, z == 0`, `w <= 8, d <= 8`), and all 8 outer pedestal boxes (`boxes[2..9]`) keep inner radial clearance `>= 16` (`dx^2 + dz^2 >= 16^2`).
   - `tests/unit/SceneryBoxRules.spec.luau`:
     - Update `fountainBoxes` count assertion to `9` (`keptBoxes(..., { [9] = true }) == 8`).
     - Verify the walkable blue pool ring point (e.g. `solid(0, 10, 4, 4, 0)`) and diagonal approach between pedestals (`solid(8, 19, 4, 4, 0)`) do NOT overlap `fountainBoxes`, while a character at the center crystal (`solid(0, 0, 2, 2, 0)`) DOES overlap `fountainBoxes[1]`.

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/EnvironmentProfiles.spec.luau` and `tests/unit/SceneryBoxRules.spec.luau` pass with updated `Env_Lobby_BluePortalFountain` assertions.
- [ ] Zero Roblox engine globals inside `EnvironmentProfiles.luau` or `SceneryBoxRules.luau`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + `lune`).

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-245.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter EnvironmentProfiles -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-245.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
