# TASK-234: Fix PenFence_Lv2 Missing Left Wall & Resolve Gym Fence/Corner Z-Fighting

- **Owner**: Codex (`GPT-6.3 Astra`)
- **Recommended Model**: Codex `GPT-6.3 Astra` *(3D Studio prefab geometry repair & coplanar Z-fighting cleanup across `ServerStorage.Prefabs.PenFence_Lv1..Lv15`)*
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) only if `LobbyWhiteboxAdapter.luau` runtime Z-stretch math needs a cross-system refactor.
- **Status**: DONE
- **Pillar**: Idle

## 1. Goal
1. Restore the missing left wall on the Lv.2 Gym fence prefab (`ServerStorage.Prefabs.PenFence_Lv2`) so all four perimeter sides (with front entrance opening) are enclosed cleanly after upgrading to Pen Lv.2.
2. Eliminate all coplanar Z-fighting (shimmering/flickering during camera movement) on Gym fence top trims (especially `PenFence_Lv6` top gold border) and corner pillar/wall junctions across `PenFence_Lv1..Lv15`, plus verify `LobbyWhiteboxAdapter.luau` runtime depth-fitting does not re-introduce overlap.

## 2. Scope & Files
### Create / Modify
- **Roblox Studio Cloud Place (`Roblox_Studio` MCP)**:
  - `ServerStorage.Prefabs.PenFence_Lv2` (restore missing left wall, posts, top rail/trim, and verify `FenceLeft` exists cleanly for depth fitting)
  - `ServerStorage.Prefabs.PenFence_Lv1` .. `PenFence_Lv15` (audit & fix all coplanar overlapping faces between wall segments, top trims/caps, and corner/gate pillars; pay special attention to `PenFence_Lv3`, `PenFence_Lv4`, and `PenFence_Lv6`)
  - Optional utility inspection/fix script under `scripts/studio/` (never under `src/`)
- **Optional Runtime Depth-Fit Guard (only if needed)**:
  - `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau` (lines ~1456–1481 `setPlotPenTier` `delta` Z-stretch loop, if stretching long top-trim/wall parts pushes them into corner pillars or causes coplanar overlap at runtime)

### Out of Scope (Do NOT touch)
- Combat, Boss telegraphs, Level-up UI, Dungeon drops, Carry Cage HUD, or DataStore schemas.
- `default.project.json` (`$ignoreUnknownInstances` must stay untouched; never map `ServerStorage.Prefabs` in Rojo).

## 3. Observed Visual Defects (User Reports)
1. **Lv.2 Gym Missing Left Wall (`2단계헬스장.png`)**:
   - After upgrading the 1F Gym (Pen) to Level 2, the entire left wall of `PenFence_Lv2` is missing while the right, back, and front-right walls render normally.
   - Note: `LobbyWhiteboxAdapter.setPlotPenTier` looks up `assembly:FindFirstChild("FenceLeft", true)` to compute `delta = depth - authored.Size.Z`. Missing `FenceLeft` both leaves the left side open and disables depth fitting on that prefab.
2. **Corner Junction Z-Fighting (`헬스장모서리.mp4`)**:
   - At the front/side corner pillar junctions (visible on blue/gold tiers such as Lv.3–Lv.4), adjacent wall segments / trim strips share exact coplanar surfaces with the corner pillar, causing flickering stripes when moving.
3. **Lv.6 Top Rim Z-Fighting (`헬스장6단계.mp4`)**:
   - On `PenFence_Lv6` (black + gold theme), the top gold border/trim bars along the left, right, and back walls share coplanar faces with the dark wall tops and/or corner pillars, causing severe shimmering across the entire top edge while moving.

## 4. Specification & Z-Fighting Prevention Rules
1. **Lv.2 Completeness**:
   - Mirror the right wall assembly (`FenceRight`, intermediate posts, horizontal rails/caps, collision) onto the left side (`FenceLeft`) of `PenFence_Lv2` with identical styling, material, collision (`CanCollide = true` on structural walls, `false` on decorative trim), and pivot symmetry around `PrimaryPart`.
2. **Coplanar Separation Contract (All `PenFence_Lv1..Lv15`)**:
   - Run an automated Studio Luau audit across every `BasePart` pair inside each `PenFence_Lv*` prefab to detect intersecting bounding boxes that share a face plane within `<= 0.02 studs`.
   - Fix every detected coplanar overlap deterministically:
     - **Top trims / gold caps / rails**: sit strictly proud of the wall top (`>= +0.04 stud` Y offset or wider by `>= +0.08 stud` in thickness/width so no top or side face is coplanar with the wall body).
     - **Wall & rail ends meeting corner/gate pillars**: inset wall/trim spans so they terminate inside the pillar volume (`-0.06` to `-0.12 stud` shorter on the shared axis) OR make corner pillars proud by `>= +0.06 stud` on all exposed faces (X, Y, Z) so pillar faces never lie flush with wall/trim faces.
     - **Duplicate overlapping parts**: remove any accidentally duplicated parts at identical CFrame/Size.
3. **Runtime Depth-Fit Verification**:
   - Test mounting `PenFence_Lv1..Lv15` onto an actual lobby `Plot_01` via `LobbyWhiteboxAdapter.setPlotPenTier` (accounting for `PlotDepth` stretching) and confirm zero coplanar faces exist **after** runtime stretching as well. If `LobbyWhiteboxAdapter.luau` stretches a part into a corner pillar or skips a trim strip, fix the stretch rule cleanly and keep `scripts/verify.ps1` passing.
4. **Save Place**:
   - Save the updated prefabs in Roblox Studio (`save_place`) after visual verification via `screen_capture` on `PenFence_Lv2` (left wall present), `PenFence_Lv6` (top rim clean from multiple camera angles), and corner pillars (no flicker).

## 5. Acceptance Criteria
- [x] `ServerStorage.Prefabs.PenFence_Lv2` has a complete left wall (`FenceLeft` + matching posts/trims) symmetrical with the right side.
- [x] Automated coplanar overlap audit reports `0` exposed coplanar face conflicts across `PenFence_Lv1..Lv15` (both raw prefab and post-`PlotDepth` stretch).
- [x] Visual `screen_capture` confirms clean rendering on Lv.2 left wall, Lv.6 top gold rim, and corner pillars.
- [x] Studio place saved (`save_place`).
- [x] If any `.luau` file under `src/` was modified, `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Codex (GPT-6.3 Astra)`**
```text
Read docs/tasks/TASK-234.md and implement strictly within its Scope & Files and Specification.
Use Roblox_Studio MCP to inspect and repair ServerStorage.Prefabs.PenFence_Lv1..Lv15 (restore the missing left wall on PenFence_Lv2 and eliminate all coplanar Z-fighting on corner pillars and top trims including PenFence_Lv6). Also verify post-stretch geometry against LobbyWhiteboxAdapter.setPlotPenTier and update LobbyWhiteboxAdapter.luau only if runtime stretching re-introduces overlap.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Verify via automated coplanar audit + screen_capture in Studio, save_place, and if any src/ file changed run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0.
On completion, update `Status` in `docs/tasks/TASK-234.md` to `DONE` and report changed prefabs/files and audit results concisely.
```
