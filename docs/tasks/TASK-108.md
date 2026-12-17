# TASK-108: Fix `Staged Skills` Scroll Snap-Back / Flicker (`IdleStateSync` Full Rebuild) & Mobile Micro-Polish

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Infra

## 1. Goal (1-2 sentences)
Fix the live bug where scrolling `Staged Skills` snaps back to the top every second and flashes a white vertical artifact along the right edge (`Bug1.png`), and apply three small mobile visual polish fixes spotted in `mobile_inven.png` (`TOTAL STATS` vs `Inspector` slight overlap, `Necklace`/`Earring` label clipping, and `Staged Skills` left accent bar corner inset).

## 2. Scope & Files
### Create / Modify
- `src/StarterPlayer/StarterPlayerScripts/Client/EquipmentHudController.client.luau`

### Out of Scope (Do NOT touch)
- Pure rules (`Shared/Rules/*`), server files (`ServerScriptService/*`), Excel sheets, or uploaded Studio assets.
- Overall 9-Slice visual design or 3-column layout structure (already verified great in `pc_inven.png` & `mobile_inven.png`).

## 3. Reference (Live Bug & Device Screenshots)
- `Bug1.png` (`Staged Skills` snap-back & flicker): `C:/Users/user/.gemini/antigravity/brain/3e2f0d3c-b83c-439d-8b4c-64a5a712011a/.user_uploaded/media_1797485134168_4b2c90b1.png`
- `mobile_inven.png` (iPhone 17 Pro): `C:/Users/user/.gemini/antigravity/brain/3e2f0d3c-b83c-439d-8b4c-64a5a712011a/.user_uploaded/media_1797485134216_d9df4c47.jpg`
- `pc_inven.png` (Desktop 16:9): `C:/Users/user/.gemini/antigravity/brain/3e2f0d3c-b83c-439d-8b4c-64a5a712011a/.user_uploaded/media_1797485134219_96bd0488.jpg`

## 4. Specification & Root-Cause Fixes

### 4.1 Root Cause #1 — `IdleStateSync` Triggering Full `render()` Every Second (Scroll Snap-Back + Flicker)
- **Bug Location**: `EquipmentHudController.client.luau` lines ~3354–3376 (`idleRemote.OnClientEvent`).
  - Every 1 second (Pen passive gold tick / dummy training), `IdleStateSync` arrives and calls `render()`, which runs `wipe(ui.allStatsHost)`, `wipe(ui.bagScroll)`, `wipe(ui.inspectorHost)` — destroying and recreating `stageScroll` and all inventory/skill rows every second!
  - Destroying `stageScroll` resets `CanvasPosition` back to `(0, 0)` every second and causes 1-frame white/layout flicker along row edges.
- **Required Fix**:
  1. **NEVER call full `render()` inside `idleRemote.OnClientEvent`!**
  2. Store a lightweight reference to the Weapon Hero Card's Mastery `TextLabel` (e.g., `ui.weaponMasteryLabel: TextLabel?`) when building the weapon card (and update `goldLabel.Text` if `payload.gold` is provided).
  3. Inside `idleRemote.OnClientEvent`: update ONLY `masteryByWeapon`, `activeWeaponType`, `ui.weaponMasteryLabel.Text` (in-place!), and `goldLabel.Text` (if present and finite) — **zero widget destruction or full modal re-render!**
  4. Guard `stateRemote.OnClientEvent` as well: if `latest` snapshot has identical equipment/stats and only `gold` changed (optional check), or when `render()` genuinely runs (equip/dismantle/lock/tab click), **preserve `CanvasPosition`** across rebuilds!

### 4.2 Root Cause #2 — Persistent `ScrollingFrame` + Explicit `CanvasSize` + Scrollbar/Flicker Lock
- **In `makeScroll` (`EquipmentHudController.client.luau` ~line 964)**:
  - Set ALL of the following explicitly so no white scrollbar artifact or overscroll bounce can ever flash:
    ```luau
    scroll.ScrollBarThickness = 0
    scroll.ScrollBarImageTransparency = 1
    scroll.ElasticBehavior = Enum.ElasticBehavior.Never
    scroll.ClipsDescendants = true
    ```
- **In `GearView.buildAllStats` (`~line 2487`)**:
  - Instead of creating/destroying `stageScroll` inside `ui.allStatsHost` on every render, keep `ui.stageScroll` as a persistent `ScrollingFrame` (just like `ui.bagScroll`), wipe only its row children on genuine stat updates, and preserve `local savedY = ui.stageScroll.CanvasPosition.Y` -> rebuild rows -> restore `ui.stageScroll.CanvasPosition = Vector2.new(0, math.clamp(savedY, 0, maxScrollY))`.
  - Compute **exact deterministic `CanvasSize`** instead of relying solely on deferred `AutomaticCanvasSize` (which causes a 1-frame height jump/flicker on rebuild):
    ```luau
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.None
    local totalHeight = #stageRows * rowHeight + math.max(0, #stageRows - 1) * 6 + 12
    scroll.CanvasSize = UDim2.fromOffset(0, totalHeight)
    ```
  - Also preserve `CanvasPosition.Y` for `ui.bagScroll` when `render()` runs (e.g. toggling Lock or Equipping an item in the bag should NOT jump the bag back to the top!).

### 4.3 Three Mobile Visual Polish Fixes (Spotted in `Bug1.png` & `mobile_inven.png`)
1. **`TOTAL STATS` Header vs `[Inspector | All Stats]` Overlap on Mobile (`mobile_inven.png`)**:
   - Constrain the `TOTAL STATS` header `TextLabel` width to `UDim2.new(1, -(togglePillWidth + pad * 2 + 10), 0, 32)` with `ResponsiveCanvas.fitText(header, 22, 8)` so it NEVER collides with the `[Inspector | All Stats]` segmented toggle on 20:9 phones.
2. **Empty Accessory Slot Label Clipping on Mobile (`mobile_inven.png`: `Neckla`, `Earrin`)**:
   - On all empty-slot bottom labels (`Armor` 8 parts & `Accessories` 5 slots), add `2px` left/right padding (`Size = UDim2.new(1, -4, 0, 18)`) and call `ResponsiveCanvas.fitText(slotLabel, 14, 6)` (`TextTruncate = Enum.TextTruncate.None`) so `"Necklace"` and `"Earring"` fit cleanly without clipping.
3. **`Staged Skills` Row Left `Accent` Bar Inset (`Bug1.png`)**:
   - Change `accent.Position = UDim2.fromOffset(4, 8)`, `accent.Size = UDim2.new(0, 4, 1, -16)`, and call `UITheme.applyCorner(accent, 2)` so the vertical status bar sits cleanly inside the rounded `rowFrame` without poking outside its corners.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `idleRemote.OnClientEvent` updates mastery/gold labels in-place and NEVER calls `render()` or wipes `ScrollingFrame` children.
- [x] `makeScroll` sets `ScrollBarThickness = 0`, `ScrollBarImageTransparency = 1`, `ElasticBehavior = Enum.ElasticBehavior.Never`, and `ClipsDescendants = true`.
- [x] `Staged Skills` uses explicit deterministic `CanvasSize` (`AutomaticCanvasSize = None`) and preserves `CanvasPosition.Y` across genuine renders (same for `ui.bagScroll`).
- [x] `TOTAL STATS` header leaves clean horizontal clearance from the `[Inspector | All Stats]` pill; empty slot labels use `fitText(..., 14, 6)`; `Accent` bar is inset `(4, 8)` with rounded corners.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + all `lune` tests).

## 7. Result
- **File**: `EquipmentHudController.client.luau` only.
- `IdleStateSync` updates the weapon mastery label and gold in place and does not call `render()`.
- `Staged Skills` keeps one `ScrollingFrame` (`AutomaticCanvasSize = None`, explicit `CanvasSize`) and restores `CanvasPosition.Y`. The bag scroller does the same on a real rebuild.
- `makeScroll` locks `ScrollBarThickness = 0`, `ScrollBarImageTransparency = 1`, `ElasticBehavior.Never`, `ClipsDescendants = true`.
- Mobile: `TOTAL STATS` width clears the Inspector pill, empty slot captions use `fitText(..., 14, 6)`, accent bar is inset `(4, 8)` with corner radius 2.
- **verify.ps1**: `PASS 635/635 (75 files)`. `luau.compile` of the controller succeeded (local-register limit).

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-108.md and implement strictly within `src/StarterPlayer/StarterPlayerScripts/Client/EquipmentHudController.client.luau`.
Fix the `IdleStateSync` full re-render bug causing `Staged Skills` scroll snap-back and edge flicker, lock scrollbar/elasticity settings with deterministic `CanvasSize` + `CanvasPosition` preservation, and apply the 3 mobile micro-polish fixes listed in Section 4.3.
Do NOT modify anything outside `EquipmentHudController.client.luau`.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed lines and test summary concisely.
```
