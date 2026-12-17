# TASK-111: Fix Skill Tree Functional Bugs (SP Sync, PC/Mobile Layout Split, Mobile Beam Double-Scale) & Mockup-Grade Visual Overhaul

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Claude Sonnet 5.5` *(Escalated per AGENTS.md: `Grok 4.7 High`'s `TASK-110` pass produced severe runtime UI bugs — PC stuck in Mobile layout, Mobile connecting beams shrunk to top-left via `UIScale` double-scaling, `Free SP: 0` / disabled `+` button, `draftRank` not reflected on rank labels, and poor visual fidelity vs approved mockups)*
- **Fallback Escalation**: N/A (already on top tier).
- **Status**: DONE (`2026-12-17`, Claude Sonnet 5.5)
- **Pillar**: Infra

## 1. Goal (1-2 sentences)
Fix all functional and responsive bugs in the Skill Tree UI (`PC` showing Mobile layout, Mobile connecting beams collapsing to top-left due to `AbsoluteSize` × `UIScale` double-scaling, `Free SP: 0` / broken `+` investing & stale `committedRank` display, and bottom drawer covering bottom nodes) and elevate `SkillTreeView.luau` to strictly match the approved PC (`16:9`) and Mobile (`20:9`) mockups.

## 2. Scope & Files
### Create / Modify
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/SkillTreeView.luau` *(full visual + functional fix to match approved PC & Mobile mockups 1:1)*
- `src/StarterPlayer/StarterPlayerScripts/Client/EquipmentHudController.client.luau` *(fix PC vs Mobile compact detection using `canvas.getMetrics().isCompact`; show `Lv. X` + `SP: free / total` header pills when `activeTab == "Skills"`; ensure fresh `RequestSync` & `skillTreeView:sync` when opening `Skills` tab; stay strictly under 200 local registers)*
- `src/ReplicatedStorage/Shared/Rules/SkillTreeUiRules.luau` *(add optional mobile Y-band remapping helper `getLayoutPos(node, isMobile)` so Mobile bottom nodes sit cleanly above the tap drawer, plus `resolveTotalEarnedPoints` helper)*
- `src/ServerScriptService/Server/Adapters/EquipmentRuntimeAdapter.luau` *(verify & guarantee `onSessionReady`, `RequestSync`, `ApplySkillTree`, and `ResetSkillTree` always reconcile & return non-zero derived `skillPoints` for Lv 1+ profiles, including when `IdleLoopAdapter` loads a legacy profile with `skillPoints = 0`)*
- `tests/unit/SkillTreeUiRules.spec.luau` *(add assertions for `getLayoutPos` mobile clearance, `resolveTotalEarnedPoints`, and `draftRank` vs `committedRank`)*

### Out of Scope (Do NOT touch)
- Excel `.xlsx` / `.txt` files, `WildHunter.csv`, `LocalizationKeys.luau`, and `assets/` PNGs.
- `Gear` (Equipment) and `Craft` tab layouts, `CombatController.client.luau`, or Dungeon adapters.
- Zoom/Pan controls or `+5`/Hold buttons (still intentionally excluded).

## 3. Reference (Live Broken Screenshots vs Approved Target Mockups)
- **Broken Live Screenshots (Fix EVERY defect visible here)**:
  - Broken PC (`pc구현상황.png`): `C:/Users/user/.gemini/antigravity/brain/a8509356-a1a7-41b6-bd11-96af8c4de798/.user_uploaded/media_1797503233545_12ad2ab5.jpg`
  - Broken Mobile (`모바일구현상황.png`): `C:/Users/user/.gemini/antigravity/brain/a8509356-a1a7-41b6-bd11-96af8c4de798/.user_uploaded/media_1797503233536_4815dab4.jpg`
- **Approved Target Mockups (Match visual hierarchy, proportions, colors, and glow)**:
  - Target PC (16:9): `C:/Users/user/.gemini/antigravity/brain/a8509356-a1a7-41b6-bd11-96af8c4de798/wildhunter_skills_ui_mockup_1797498032848.jpg`
  - Target Mobile (Landscape): `C:/Users/user/.gemini/antigravity/brain/a8509356-a1a7-41b6-bd11-96af8c4de798/wildhunter_skills_mobile_ui_v2_1797498110293.jpg`

## 4. Exact Root Causes & Mandatory Fixes

### 4.1 Critical Bug #1 — PC Rendering Mobile Layout (`InputMode.get() == "Touch"` False Positive)
- **Root Cause**: `EquipmentHudController` passed `InputMode.get() == "Touch"` to `tree:setLayoutMode(...)`. On touchscreen Windows PCs or Roblox Studio after using Device Emulator, `InputMode.get()` reports `"Touch"` even on a `1920×1080` PC window — hiding the right 32% PC Inspector and showing the mobile bottom bar + overlay drawer.
- **Required Fix**:
  - Compute `local function isCompactSkillLayout(): boolean`:
    - Read `local metrics = canvas.getMetrics()`
    - Return `metrics.isCompact == true` (i.e., `math.min(metrics.safeWidth, metrics.safeHeight) < ResponsiveUiRules.COMPACT_SHORT_EDGE`, which is `500` screen px — true on iPhone/Android phones, FALSE on Desktop 1080p/1440p/4K, PC Windowed, and iPad/Tablets!).
  - Call `tree:setLayoutMode(isCompactSkillLayout())` at init, inside `canvas.onResized(...)`, inside `InputMode.onChanged(...)`, and inside `openMenu("Skills")` / `selectTab("Skills")`!

### 4.2 Critical Bug #2 — Mobile Connecting Lines Shrunk to 13% in Top-Left (`AbsoluteSize` × `UIScale` Double Scaling)
- **Root Cause**: `SkillTreeView.layoutBeams()` computed `x1 = fromX * size.X`, `dist = sqrt(dx^2 + dy^2)` using `ui.constellation.AbsoluteSize` (which is **post-`UIScale` screen pixels**, e.g. `0.36×` on iPhone) and passed them into **`UDim2.fromOffset(...)`**, which Roblox's `ResponsiveCanvas` `UIScale` scaled down by `0.36×` **a second time**!
- **Required Fix (Zero-Drift Scale Math — Exact on Every `UIScale`)**:
  ```luau
  local function layoutBeams()
      local size = ui.constellation.AbsoluteSize
      if size.X <= 1 or size.Y <= 1 then
          return
      end
      for _, segment in ui.segments do
          local dx = (segment.toX - segment.fromX) * size.X
          local dy = (segment.toY - segment.fromY) * size.Y
          local dist = math.sqrt(dx * dx + dy * dy)
          local midX = (segment.fromX + segment.toX) * 0.5
          local midY = (segment.fromY + segment.toY) * 0.5
          local lengthScale = math.max(dist / size.X, 0.001)
          local angle = math.deg(math.atan2(dy, dx))
          -- Apply to both core beam and optional outer glow beam:
          beam.AnchorPoint = Vector2.new(0.5, 0.5)
          beam.Position = UDim2.fromScale(midX, midY)
          beam.Size = UDim2.new(lengthScale, 0, 0, thicknessDesignPx)
          beam.Rotation = angle
      end
  end
  ```
  - **Why this is mathematically exact**: `Position` is in `Scale` (`0..1`), and `Size.X.Scale = dist / size.X` evaluates to `(dist / size.X) * size.X = dist` screen pixels regardless of whether `UIScale` is `0.36`, `1.0`, or `2.0`! Also invoke `task.defer(layoutBeams)` right after `applyLayout()` and whenever `skillPage:GetPropertyChangedSignal("Visible")` becomes `true` so beams are never stale on first open.

### 4.3 Critical Bug #3 — `Free SP: 0` / Unable to Invest Skills / Stale Rank Labels
- **Root Causes & Defenses**:
  1. **Investigate & Harden Server SP Derivation (`EquipmentRuntimeAdapter.luau` + `EquipmentSessionDomain.luau`)**:
     - Verify why a Lv 1 player with `Used: 0` could receive `skillPoints == 0` in Studio:
       - Check `EquipmentRuntimeAdapter.init()`: confirm `TableData.rows("HunterLevelDataSheet")` populates `data.hunterLevelsByLevel[1]` (`skillPointsReward = 1`).
       - In `EquipmentSessionDomain.reconcileSkillState`: if `data.hunterLevelsByLevel` is unexpectedly empty, fallback to `math.max(1, math.floor(profile.hunterLevel))` so Lv 1+ profiles NEVER collapse to `0` total earned SP!
       - In `EquipmentRuntimeAdapter.onEquipmentAction`: when `"RequestSync"` arrives, run `EquipmentSessionDomain.reconcileSkillState(profile, loaded)` and commit if changed BEFORE `fireResult` (same as `onSessionReady`), so even if a client opened the menu right after join/reset, the profile is guaranteed reconciled with `skillPoints >= 1` at Lv 1!
  2. **Harden Client SP Derivation (`SkillTreeView.luau` + `SkillTreeUiRules.luau`)**:
     - Pass `catalog.hunterLevelsByLevel` (already built by `EquipmentTableLoader.build`) into `SkillTreeView.create`.
     - Add `SkillTreeUiRules.resolveTotalEarnedPoints(hunterLevel, snapshotSkillPoints, usedCommitted, hunterLevelsByLevel)`:
       - Computes `fromSnapshot = safeFree + usedCommitted` and `fromTable = HunterLevelRules.getTotalEarnedSkillPoints(hunterLevel, hunterLevelsByLevel)` (fallback `math.max(1, hunterLevel)` if table empty).
       - Uses `math.max(fromSnapshot, fromTable)` when `snapshotSkillPoints == 0 and usedCommitted == 0` (eliminating `Free SP: 0` on fresh/un-reconciled snapshots while still respecting server authority on Apply!).
     - Also when `openMenu("Skills")` or `selectTab("Skills")` opens the Skills tab, call `actionRemote:FireServer("RequestSync")` if `latest.skillPoints == 0` and no skills are invested yet, so the server pushes a fresh reconciled snapshot immediately.
  3. **Display `draftRank` Instead of `committedRank` on Live Labels (`SkillTreeView.luau`)**:
     - Change `widget.rank.Text` (`%d/%d`), `ui.rankLabel.Text` (`Rank %d / %d`), and `ui.drawerRank.Text` (`Rank %d/%d`) from `committedRank` to **`draftRank`** so clicking `+` / `-` immediately updates the rank display (`0/10` -> `1/10` + green `+1` badge) matching the approved mockup!
  4. **Block Click-Through on Floating Mobile Drawer**:
     - Set `drawer.Active = true` so tapping inside the mobile overlay drawer NEVER clicks through to `BoardCatcher` (which dismisses the drawer) or underlying nodes!
     - Ensure `drawerMinus` / `drawerPlus` and PC `minus` / `plus` have `ZIndex` strictly above `drawer` / `inspector` and are NEVER overlapped by invisible catcher frames.

### 4.4 Critical Visual Overhaul — Match Approved PC & Mobile Mockups 1:1
1. **Remove Dead Navy Margins (Fill Full Board Width)**:
   - **REMOVE `UIAspectRatioConstraint`** from `board`!
   - **PC (`isMobile == false`)**:
     - `boardCard`: `Position = UDim2.fromOffset(0, 0)`, `Size = UDim2.new(0.68, -7, 1, 0)` (`PanelCard` 9-Slice).
     - `board`: `Position = UDim2.fromOffset(10, 10)`, `Size = UDim2.new(1, -20, 1, -20)` (`PanelInset` 9-Slice, fills 100% of `boardCard` — zero dead slabs!).
     - `inspector`: `Position = UDim2.new(0.68, 7, 0, 0)`, `Size = UDim2.new(0.32, -7, 1, 0)` (`PanelCard` 9-Slice, visible!).
   - **Mobile (`isMobile == true`)**:
     - `boardCard`: `Position = UDim2.fromOffset(0, 0)`, `Size = UDim2.new(1, 0, 1, -78)` (`PanelCard` 9-Slice, full 100% width!).
     - `board`: `Position = UDim2.fromOffset(8, 8)`, `Size = UDim2.new(1, -16, 1, -16)` (`PanelInset` 9-Slice).
     - `mobileStrip`: `Position = UDim2.new(0, 0, 1, -68)`, `Size = UDim2.new(1, 0, 0, 68)` — sleek bottom bar.
2. **Header `Lv. X` & `SP: free / total` Pills (`EquipmentHudController.client.luau`)**:
   - In the modal top-right header (where `Gold` and `Bag` pills live), add two compact `PanelInset`-styled header pills visible ONLY when `activeTab == "Skills"` (hiding `Gold`/`Bag` pills while on `Skills`, restoring them on `Gear`/`Craft`):
     - `Lv. {level}` (bold white text `#F8FAFC`)
     - Gold icon (`HudIconUtil.Ids.Gold` or gold dot) + `SP: {free} / {total}` (bold gold/white text, live-updated from `SkillTreeView` draft summary or snapshot!).
3. **Mobile Vertical Clearance (Zero Drawer Overlap with Bottom Nodes)**:
   - Add `SkillTreeUiRules.getLayoutPos(node, isMobile: boolean): (number, number)`:
     - On **PC (`isMobile == false`)**: returns `(node.posX, node.posY)` (`0.22` top / `0.50` spine / `0.78` bottom).
     - On **Mobile (`isMobile == true`)**: remaps Y slightly upward so the bottom floating drawer NEVER covers bottom nodes or labels:
       - Top row (`posY < 0.5`): `0.18`
       - Central spine hubs: `0.43`
       - Bottom row (`posY > 0.5`): `0.66`
       - Floating drawer sits cleanly at `AnchorPoint(0.5, 1)`, `Position = UDim2.new(0.5, 0, 1, -76)`, `Size = UDim2.new(0.56, 0, 0, 102)` (strictly below `Y = 0.76`, zero overlap with bottom `0.66` nodes + labels!).
   - Use `getLayoutPos` for both nodes AND `buildConstellation(..., isMobile)` hubs/segments so beams stay 100% centered on both PC and Mobile!
4. **Diablo-Style Glowing Central Spine & Arcane Backdrop**:
   - Inside `board` (`ZIndex = 1`, `ClipsDescendants = true`), add 3 subtle concentric arcane circle rings (`Frame` with `BackgroundTransparency = 1`, `UICorner(0.5, 0)`, `UIStroke` color `#334155`, `Transparency = 0.82`, `Thickness = 1.5`) centered at `(0.5, 0.5)` (`Size = 360px / 540px / 720px`) matching the mockup's subtle constellation backdrop.
   - **Spine Segments**: Render as **2-layer beams**:
     - Lit (`toHub.unlocked == true`): outer warm glow beam (`thickness = 14`, `#EF4444`/`#F97316`, `Transparency = 0.65`, rounded) + crisp inner core (`thickness = 5`, `#FDE047` -> `#F97316`, `Transparency = 0`).
     - Unlit (`toHub.unlocked == false`): double-track dark slate (`thickness = 8`, `#1E293B` fill + `1.5px` `#334155` stroke).
   - **Branch Segments**:
     - Lit (`draftRank > 0`): outer glow (`thickness = 10`, `#F59E0B`, `Transparency = 0.72`) + crisp bright gold core (`thickness = 4`, `#FDE047`).
     - Unlit: subtle slate line (`thickness = 3`, `#334155`, `Transparency = 0.35`).
5. **Rich Hub Medallions & High-Contrast Shaped Skill Nodes**:
   - **5 Level Hubs (`76×76` PC / `64×64` Mobile)**:
     - Unlocked hub: dark crimson-gold medallion (`#451A1A` top -> `#1E1B2E` bottom vertical gradient, `3.5px` gold `#F59E0B` border + `2px` `#090D16` outer ring) with bold white `"Lv 1"` / `"Lv 5"` / `"Lv 10"` / `"Lv 15"` text.
     - Locked hub: dark slate `#141B2D` medallion with `#475569` border, centered small golden padlock (`HudIconUtil.Ids.UiLock`, `20×20` at `Y = 0.34`) **AND** clear muted `"Lv 35"` label (`Y = 0.70`) so players always see WHICH level unlocks every locked hub!
   - **13 Skill Nodes**:
     - Larger crisp sizes: PC `Circle = 78px`, `Square = 82px`, `Diamond = 64px` (rotated 45° -> ~90px visual span); Mobile `Circle = 64px`, `Square = 68px`, `Diamond = 54px`.
     - Rich depth: inner dark-to-warm vertical `UIGradient` (warm amber-bronze `#452414 -> #1C1917` when invested/maxed, deep slate `#1E293B -> #0F172A` when available, dark muted `#0F172A` when locked), crisp icon (`68%` scale), top-right emerald `+N` pill when `delta > 0` (amber `-N` when `delta < 0`).
     - Selected state: bright radiant white-gold `UIStroke` (`4px`, `#FEF08A`) + subtle outer glow halo (`SlotSelected` for Square, glowing circular/diamond stroke for Circle/Diamond — NEVER put a square `SlotSelected` image on top of a Circle or Diamond!).
     - Rank badge below node: compact dark pill (`#0F172A`, `56×22`, `UICorner(6)`, `1.5px` stroke) displaying `5/10` (or `Lv 35` + small corner padlock icon on the node's bottom-right when locked).
     - Title label: wider container (`150×24` PC / `124×20` Mobile, `TextWrapped = false`, `ResponsiveCanvas.fitText(..., 17, 8)`) so full names (`"Attack Mastery I"`, `"Skill 1 Power"`, `"Part Breaker"`) never clip to 1 word!
6. **PC Right Inspector & Mobile Bottom Bar Polish**:
   - **PC Right Inspector**: Match `wildhunter_skills_ui_mockup_1797498032848.jpg` cleanly:
     - Top header: `76×76` shaped icon frame + bold title + horizontal pill row (`Rank 5 / 10` gold pill + `+2 Draft` emerald pill side by side — NOT overlapping!) + unlock subtitle below.
     - Recessed `PanelInset` stat preview box: `Current Effect`, `Draft Preview` (bright emerald `#4ADE80` when `delta ~= 0`), `Next Rank (6/10)` (or gold `Max Rank Reached`).
     - Clean `[-]` / `[+]` 9-Slice `PopButton`s (`height = 56px`) + `Cost: 1 SP` centered below.
     - `Free Reset · Lobby Only` centered above `RESET ALL` (crimson) & `APPLY` / `APPLY (N)` (emerald with gold glow border when dirty).
   - **Mobile Bottom Bar**:
     - Left: compact auto-sized dark-slate/gold-bordered pill (`height = 44px`, padding `14px`, `Free SP: N` in bright gold — NOT a giant full-width yellow rectangle!) + subtle muted `Lobby Only Reset` pill beside it.
     - Right: crisp side-by-side `RESET ALL` (crimson, `170×52`) and `APPLY (N)` (emerald, `190×52`) `PopButton`s.
   - **Top-Left Board Pills (PC only — hide duplicate `Free SP` pill on Mobile since Mobile has it in the bottom bar!)**:
     - `Used: N` (dark slate pill `#1E293B` with `#475569` rim)
     - `Pending: +N` (emerald pill `#14532D` with `#22C55E` rim & `#4ADE80` text, visible when dirty)
     - `Free SP: N` (warm dark amber pill `#422006` with `#F59E0B` rim & `#FDE047` text)

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `SkillTreeUiRules.getLayoutPos` returns PC coordinates (`0.22 / 0.50 / 0.78`) when `isMobile == false` and shifted Mobile coordinates (`0.18 / 0.43 / 0.66`) when `isMobile == true`, verified non-overlapping with the mobile drawer band (`Y >= 0.78`) in `tests/unit/SkillTreeUiRules.spec.luau`.
- [ ] `SkillTreeUiRules.resolveTotalEarnedPoints` returns `>= 1` at Hunter Lv 1 even if a stale snapshot passes `skillPoints = 0` with `usedCommitted = 0`.
- [ ] `SkillTreeView.luau` uses pure `Scale`-based beam positioning/length (`UDim2.fromScale` + `UDim2.new(dist / size.X, 0, 0, thickness)`) with ZERO `AbsoluteSize`-to-`Offset` double scaling, removes `UIAspectRatioConstraint` dead margins, displays `model.draftRank`, sets `drawer.Active = true`, and matches PC/Mobile mockups.
- [ ] `EquipmentHudController.client.luau` switches PC vs Mobile via `canvas.getMetrics().isCompact`, displays `Lv. X` & `SP: free / total` header pills on `Skills` tab, and compiles cleanly under Luau's 200 local-register limit.
- [ ] `EquipmentRuntimeAdapter.luau` reconciles skill state on both `onSessionReady` and `RequestSync`, guaranteeing Lv 1+ profiles always receive accurate `skillPoints`.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content checks + all `lune` tests).

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Claude Sonnet 5.5`**
```text
Read docs/tasks/TASK-111.md and inspect the broken screenshots + approved PC/Mobile mockups referenced in Section 3.
Fix ALL functional defects (PC stuck in Mobile layout via InputMode==Touch, Mobile connecting beams double-scaled by UIScale, Free SP: 0 / unclickable + button & committedRank vs draftRank display, mobile drawer covering bottom nodes / missing Active=true) and overhaul SkillTreeView.luau + EquipmentHudController.client.luau header pills so both PC and Mobile match the approved mockups cleanly.
Do NOT modify Excel sheets, WildHunter.csv, LocalizationKeys.luau, or Gear/Craft tab layouts.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, confirm EquipmentHudController.client.luau compiles cleanly (no 200 local-register error), and report changed files and test summary concisely.
```
