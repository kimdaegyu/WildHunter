# TASK-110: Official Fixed-Board Diablo-Style Skill Tree GUI (`SkillTreeUiRules`, `SkillTreeView`, Draft/Popups & Mobile Overlay)

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Infra

## 1. Goal (1-2 sentences)
Replace the temporary list-based Skills tab inside `EquipmentHudController` with the approved production Diablo-style Fixed-Board Skill Tree GUI (`SkillTreeView.luau` + pure `SkillTreeUiRules.luau`), supporting Draft Mode (`-`/`+` & highlighted `APPLY (N)`), Dirty-Close/Tab-Switch confirm popup, Free Lobby-Only `RESET ALL` 2nd confirm popup, Dungeon Read-Only lockout, PC persistent right inspector vs Mobile tap-to-inspect overlay drawer, and Left-Rail unspent-SP red-dot badge.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/SkillTreeUiRules.luau` *(NEW — 100% pure Luau Draft state machine, hub spine/branch layout model, stat effect preview math, Dungeon read-only checks, and spendable-SP red-dot detector)*
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/SkillTreeView.luau` *(NEW — dedicated Roblox UI module mounted inside `EquipmentHudController`'s `skillPage` so `EquipmentHudController` stays safely under Luau's 200 local-register limit)*
- `src/StarterPlayer/StarterPlayerScripts/Client/EquipmentHudController.client.luau` *(mount `SkillTreeView` inside `skillPage`; wire `ApplySkillTree` & `ResetSkillTree` remote actions, error/success toasts, Dirty-State guard on modal `X` close and `Gear`/`Craft` tab switches, `ActiveFloor` attribute listener for Dungeon read-only, and red-dot badge on `skillMenu`; keep `IdleStateSync` completely isolated from rebuilding `SkillTreeView`)*
- `tests/unit/SkillTreeUiRules.spec.luau` *(NEW — comprehensive Lune unit tests covering Draft transitions, Dirty checks, bounds, 5-hub/13-node non-overlap geometry across PC & Mobile, Dungeon read-only, and red-dot badge)*

### Out of Scope (Do NOT touch)
- `SkillTreeRules.luau`, `HunterLevelRules.luau`, `EquipmentStatsRules.luau`, `EquipmentTableLoader.luau`, and all `ServerScriptService/*` files — already completed in `TASK-109`.
- Excel `.xlsx`/`.txt` files, `WildHunter.csv`, `LocalizationKeys.luau`, and `assets/` PNG skins/atlases.
- Equipment (`Gear`) tab and `Craft` tab layouts (already polished in `TASK-107` / `TASK-108`).
- Zoom/Pan controls, `+5` / Hold-to-increment buttons (explicitly deferred).

## 3. Reference (Approved Visual Mockups & Existing UI Primitives)
- **Approved PC (16:9) Mockup**: `C:/Users/user/.gemini/antigravity/brain/a8509356-a1a7-41b6-bd11-96af8c4de798/wildhunter_skills_ui_mockup_1797498032848.jpg`
- **Approved Mobile Landscape Mockup**: `C:/Users/user/.gemini/antigravity/brain/a8509356-a1a7-41b6-bd11-96af8c4de798/wildhunter_skills_mobile_ui_v2_1797498110293.jpg`
- **UI Guidelines SSOT**: `docs/UI_GUIDELINES.md` (Style 1 Deep Slate Action Pop, `1920×1080` `ResponsiveCanvas`, 9-Slice `UiSkinAssets`, `PopButton`, `UITheme`, `HudIconUtil`, `InputMode`).
- **Pre-synced Localization Keys** (already in `ReplicatedStorage.Core.LocalizationKeys`):
  - `SkillUi_Title`, `SkillUi_SpSummary`, `SkillUi_UsedPill`, `SkillUi_PendingPill`, `SkillUi_FreeSpPill`, `SkillUi_RankBadge`, `SkillUi_DraftDelta`, `SkillUi_DraftDeltaNeg`, `SkillUi_UnlockAt`, `SkillUi_UnlockedAt`, `SkillUi_CurrentEffect`, `SkillUi_DraftPreview`, `SkillUi_NextRank`, `SkillUi_MaxRankReached`, `SkillUi_CostSp`, `SkillUi_LobbyOnlyHint`, `SkillUi_DungeonReadOnlyBanner`, `SkillUi_Btn_ResetAll`, `SkillUi_Btn_Apply`, `SkillUi_Btn_ApplyCount`, `SkillUi_Btn_Confirm`, `SkillUi_Btn_Cancel`, `SkillUi_Btn_Discard`, `SkillUi_Popup_ResetTitle`, `SkillUi_Popup_ResetBody`, `SkillUi_Popup_DiscardTitle`, `SkillUi_Popup_DiscardBody`, `SkillUi_Toast_Applied`, `SkillUi_Toast_Reset`, `SkillUi_Err_InDungeon`, `SkillUi_HubLabel`, `SkillUi_SelectPrompt`.

## 4. Specification & Data Contracts

### 4.1 `SkillTreeUiRules.luau` (Pure Luau — Zero Roblox Globals)
```luau
export type DraftSession = {
	hunterLevel: number,
	totalEarnedPoints: number,
	committedRanks: { [number]: number },
	draftRanks: { [number]: number },
	selectedNodeId: number?,
	inDungeon: boolean,
}

export type DraftSummary = {
	usedCommitted: number,
	usedDraft: number,
	freePoints: number,
	pendingAdded: number,      -- sum of max(0, draft - committed)
	pendingChangedCount: number, -- sum of abs(draft - committed)
	isDirty: boolean,
	canApply: boolean,         -- not inDungeon and isDirty
	canReset: boolean,         -- not inDungeon and usedCommitted > 0
}

export type NodeVisualState = "Locked" | "Available" | "Invested" | "Maxed"

export type NodeViewModel = {
	nodeId: number,
	committedRank: number,
	draftRank: number,
	maxRank: number,
	delta: number,             -- draftRank - committedRank
	unlockHunterLv: number,
	unlocked: boolean,
	visualState: NodeVisualState,
	canIncrement: boolean,     -- not inDungeon and unlocked and draftRank < maxRank and freePoints >= nextCost
	canDecrement: boolean,     -- not inDungeon and draftRank > 0
	currentEffectPct: number,  -- committedRank * valuePerRank * 100
	draftEffectPct: number,    -- draftRank * valuePerRank * 100
	nextEffectPct: number?,    -- (draftRank + 1) * valuePerRank * 100 if draftRank < maxRank
}

export type HubModel = {
	tier: number,
	unlockHunterLv: number,
	posX: number,              -- average PosX of tier nodes (0.08, 0.26, 0.50, 0.74, 0.92)
	posY: number,              -- 0.50
	unlocked: boolean,
}

export type BranchSegment = {
	fromX: number,
	fromY: number,
	toX: number,
	toY: number,
	lit: boolean,              -- true when target hub/node is unlocked (or invested)
	kind: "Spine" | "Branch",
}
```
Required exported functions:
1. `SkillTreeUiRules.createDraft(hunterLevel, totalEarnedPoints, committedRanks, nodes, inDungeon, preferredSelectedId?) -> DraftSession`
   - Deep-copies `committedRanks` into `draftRanks`; defaults `selectedNodeId` to `preferredSelectedId` (if valid in `nodes`) or lowest-tier node (`13`) on PC (`nil` allowed on Mobile before tap).
2. `SkillTreeUiRules.increment(session, nodes, nodeId) -> DraftSession`
   - Immutable transition; no-op if `session.inDungeon`, locked (`hunterLevel < unlockHunterLv`), `draftRank >= maxRank`, or `freePoints < cost`.
3. `SkillTreeUiRules.decrement(session, nodes, nodeId) -> DraftSession`
   - Immutable transition; no-op if `session.inDungeon` or `draftRank <= 0`. (Free lobby respec allows lowering below `committedRank` inside Draft as well!)
4. `SkillTreeUiRules.discardDraft(session) -> DraftSession`
   - Resets `draftRanks` back to a fresh clone of `committedRanks`.
5. `SkillTreeUiRules.summarize(session, nodes) -> DraftSummary`
6. `SkillTreeUiRules.getNodeViewModel(session, nodes, nodeId) -> NodeViewModel?`
7. `SkillTreeUiRules.buildConstellation(nodes, hunterLevel, draftRanks) -> ({ HubModel }, { BranchSegment })`
   - Groups nodes by `tier` (ascending `1..5`), computes hub `posX` = average `posX` of nodes in that tier (for our 13-node sheet: `0.08, 0.26, 0.50, 0.74, 0.92`), `posY = 0.50`, `unlocked = hunterLevel >= minUnlockLvInTier`.
   - Emits `Spine` segments strictly between consecutive hubs (`hub[i]` -> `hub[i+1]`, `lit = hub[i+1].unlocked`).
   - Emits `Branch` segments strictly from each node's own tier hub `(hub.posX, 0.50)` to `(node.posX, node.posY)` — **NEVER cross-tier node-to-node lines** (`lit = (draftRanks[node.id] or 0) > 0`).
8. `SkillTreeUiRules.hasSpendablePoints(hunterLevel, freePoints, committedRanks, nodes) -> boolean`
   - Returns `true` iff `freePoints > 0` AND at least one node in `nodes` satisfies `hunterLevel >= unlockHunterLv` AND `(committedRanks[id] or 0) < maxRank` AND `freePoints >= cost`. Prevents permanent red-dot when all unlocked nodes are maxed!
9. `SkillTreeUiRules.toApplyPayload(session) -> { [string]: number }`
   - Serializes non-zero `draftRanks` into string-keyed map (`{ ["13"] = 5, ... }`) ready for `ApplySkillTree`.

### 4.2 `SkillTreeView.luau` — Official Fixed-Board GUI (PC + Mobile)
- Export constructor:
  ```luau
  export type Callbacks = {
      onApply: (ranksPayload: { [string]: number }) -> (),
      onReset: () -> (),
  }
  export type SkillTreeViewHandle = {
      sync: (snapshot: any, inDungeon: boolean, forceDiscardDraft: boolean?) -> (),
      setLayoutMode: (isMobile: boolean) -> (),
      isDirty: () -> boolean,
      discardDraft: () -> (),
      requestDiscardConfirm: (onConfirmed: () -> ()) -> (),
      destroy: () -> (),
  }
  function SkillTreeView.create(parent: GuiObject, catalog: any, callbacks: Callbacks): SkillTreeViewHandle
  ```
- **Visual Rules (Matching Approved Mockups + `docs/UI_GUIDELINES.md`)**:
  1. **Zero Scrollbars, Zero Zoom/Pan**: Mount everything inside `parent` (`skillPage`).
  2. **Responsive Split**:
     - **PC (`isMobile == false`)**:
       - Left `~68%` (`PanelCard` 9-Slice -> recessed `PanelInset` constellation board with `UIAspectRatioConstraint` `AspectRatio = 1.6`, centered).
       - Top-left overlay pills inside board: `Used: N` (slate), `Pending: +N` (emerald, visible only when `pendingChangedCount > 0`), `Free SP: N` (gold).
       - Right `~32%` (`PanelCard` 9-Slice persistent Inspector):
         - Header: Shaped icon frame + localized node name + `Rank N / 10` gold pill + `+N Draft` emerald pill (when `delta ~= 0`) + `Lv.X Unlocked` / `Unlocks at Hunter Lv. X` subtitle.
         - `PanelInset` Effect Preview card:
           - `Current Effect`: formatted stat line (`+30% Skill 1 Damage`)
           - `Draft Preview` (visible when `delta ~= 0`, emerald text): `+50% Skill 1 Damage (+20%)`
           - `Next Rank (6/10)` (or `Max Rank Reached` in gold)
         - Adjust Row: side-by-side 9-Slice `PopButton`s **`-`** (`Danger`/`Neutral`, dimmed when `not canDecrement`) and **`+`** (`Primary` Emerald, dimmed when `not canIncrement`) + `Cost: 1 SP` label underneath.
         - Bottom Footer: `Free Reset · Lobby Only` caption + side-by-side **`RESET ALL`** (`Danger` Crimson) and **`APPLY` / `APPLY (N)`** (`Primary` Emerald with glowing gold `UIStroke` highlight when `isDirty`, dimmed when clean or in Dungeon).
     - **Mobile (`isMobile == true`)**:
       - Top/Center `~84%` height: **100% full-width** recessed `PanelInset` constellation board (`UIAspectRatioConstraint` `AspectRatio = 1.85` centered cleanly). Clicking empty board area dismisses the floating inspector drawer.
       - Bottom `~16%` action strip: Left `Free SP: N` gold pill + `Lobby Only Reset` subtle pill; Right `RESET ALL` (crimson) + `APPLY (N)` (emerald).
       - **Floating Tap-to-Inspect Overlay Drawer** (hidden until a node is tapped; `ZIndex = 20` anchored bottom-center just above the bottom action strip):
         - Compact `PanelCard` 9-Slice with gold/cyan rim (`~64%` width, `~124` design px tall): Left shaped icon + Node Name + `Rank N/10` + `+N` badge + single-line stat preview (`+30% → +50% Skill 1 DMG`); Right large touch-friendly `-` and `+` `PopButton`s; Top-right small `×` dismiss button (`HudIconUtil.Ids.UiCloseX`).
  3. **Constellation Rendering (`buildConstellation`)**:
     - Draw `Spine` and `Branch` segments using thin rotated `Frame` beams positioned via `(fromX + toX)/2`, `(fromY + toY)/2`, `Rotation = math.deg(math.atan2(dyPx, dxPx))`, `Size = UDim2.fromOffset(distPx, thickness)` updated cleanly on `board:GetPropertyChangedSignal("AbsoluteSize")` so lines connect exact centers across ALL aspect ratios (PC 16:9, iPad 4:3, Mobile 20:9, Windowed resize)!
     - Draw 5 Hub medallions (`Lv 1`, `Lv 5`, `Lv 10`, `Lv 15`, `Lv 35`) along `Y = 0.50`: crimson-gold border when unlocked, dimmed slate + `HudIconUtil.Ids.UiLock` icon when locked.
     - Draw 13 Node buttons at `(node.posX, node.posY)`:
       - Shape: `Circle` (`UICorner(0.5, 0)`), `Square` (`UICorner(0, 14)`), `Diamond` (45° rotated outer container + `-45°` counter-rotated inner icon).
       - Icon: `HudIconUtil.applyIcon(iconImg, node.iconId)`.
       - Selection Ring: Bright white/gold `UIStroke` / `SlotSelected` overlay on `selectedNodeId`.
       - Pending Draft Badge: Top-right emerald pill `+N` (or amber `-N`) when `delta ~= 0`.
       - Bottom Rank Pill: `5/10` (or `Lv 35` + tiny padlock icon `9048` when locked).
       - Node short title above (for top-row nodes) or below (for bottom-row nodes) using `ResponsiveCanvas.fitText(..., 16, 7)` and `AutoLocalize = false`.
  4. **Dungeon Read-Only Banner**:
     - When `inDungeon == true`, display a compact crimson/amber top pill inside the board (`SkillUi.DungeonReadOnlyBanner`), disable `-`, `+`, `RESET ALL`, `APPLY`, and discard any unsaved draft.
  5. **Two Confirmation Popups (Modal Overlays inside `SkillTreeView`, `ZIndex = 40`)**:
     - **Reset Confirm Popup**: Shows `SkillUi.Popup.ResetTitle`, `SkillUi.Popup.ResetBody` with `{points = usedCommitted}`, `[Cancel]` + `[Confirm]`. Confirm fires `callbacks.onReset()`.
     - **Unsaved Draft Discard Popup**: Shows `SkillUi.Popup.DiscardTitle`, `SkillUi.Popup.DiscardBody`, `[Cancel]` + `[Discard]`. Discard clears draft and runs `onConfirmed()`.

### 4.3 `EquipmentHudController.client.luau` Wiring (Minimal & Register-Safe)
1. Remove the legacy `skillScroll` / `buildSkills` loop; create a single persistent `skillTreeView = SkillTreeView.create(skillPage, catalog, { onApply = ..., onReset = ... })`.
2. Wire `onApply` -> `fireAction("ApplySkillTree", { ranks = ranksPayload })`; `onReset` -> `fireAction("ResetSkillTree", {})`.
3. On `EquipmentStateSync`:
   - If `lastAction == "ApplySkillTree"` and `ok`: play `"Upgrade"` cue, show `SkillUi_Toast_Applied`, sync `skillTreeView` with `forceDiscardDraft = true`.
   - If `lastAction == "ResetSkillTree"` and `ok`: play `"Upgrade"` cue, show `SkillUi_Toast_Reset` (`{ points = payload.refundedSkillPoints or 0 }`), sync `skillTreeView` with `forceDiscardDraft = true`.
   - On error `reason == "InDungeon"`: map in `errorKey` to `LocalizationKeys.SkillUi_Err_InDungeon`.
   - On normal state syncs while `activeTab == "Skills"`: call `skillTreeView:sync(snapshot, isInDungeon(), false)` (preserving active Draft unless committed ranks/level changed).
4. **Dirty Guard**:
   - Before switching from `"Skills"` tab to `"Gear"` / `"Craft"`, OR closing the modal via `X` / Escape while `activeTab == "Skills"` and `skillTreeView:isDirty()`: call `skillTreeView:requestDiscardConfirm(proceedFn)` instead of closing immediately!
5. **InputMode & Dungeon Attribute Live Sync**:
   - Call `skillTreeView:setLayoutMode(InputMode.get() == "Touch")` on init and inside `InputMode.onChanged`.
   - Listen to `LocalPlayer:GetAttributeChangedSignal("ActiveFloor")` to update `inDungeon` live (`(LocalPlayer:GetAttribute("ActiveFloor") or 0) > 0`).
6. **Left-Rail Red-Dot Badge**:
   - Mount a small crimson-gold circular dot (`14×14` design px with `#090D16` stroke) at the top-right corner of `skillMenu`; toggle `.Visible = SkillTreeUiRules.hasSpendablePoints(snapshot.hunterLevel, snapshot.skillPoints, numericMap(snapshot.skillRanks), skillNodes)`.
7. **Keep `IdleStateSync` Isolated (`TASK-108` invariant)**:
   - `idleRemote.OnClientEvent` MUST NOT call `render()` or touch `skillTreeView`.
8. **Verify `luau.compile`**: Check in Lune or verify script that `EquipmentHudController.client.luau` compiles cleanly without exceeding Luau's 200 local-register limit.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/SkillTreeUiRules.spec.luau` verifies:
  - Draft `increment` / `decrement` / `discardDraft` / `isDirty` / `toApplyPayload` including lowering below `committedRank` in Lobby.
  - `inDungeon == true` blocks `increment`, `decrement`, `canApply`, and `canReset`.
  - `buildConstellation` on real `SkillTreeDataSheet.txt` produces exactly **5 hubs** (`Lv 1, 5, 10, 15, 35`), **4 spine segments**, and **13 hub-to-node branch segments** (zero node-to-node cross-tier links), with non-overlapping node spacing (`minDist >= 0.10` in normalized space).
  - `hasSpendablePoints` returns `false` when SP == 0 OR when all unlocked nodes are already at `MaxRank` (even if SP > 0), and `true` when an unlocked node can be upgraded.
- [x] `SkillTreeView.luau` uses `ResponsiveCanvas.fitText`, `AutoLocalize = false`, `LocalizationKeys`, `UiSkinAssets`/`UITheme`/`PopButton`, and `HudIconUtil` — zero hardcoded player-facing English/Korean strings and zero scrollbars/zoom controls.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content checks + all `lune` tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/SkillTreeUiRules.luau`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-110.md and implement strictly within its Scope & Files and Data Contracts.
Match the approved PC and Mobile visual mockups referenced in Section 3 (5-hub 13-node fixed constellation board, zero scrollbars/zoom, PC right inspector, Mobile tap-to-inspect bottom overlay drawer, Reset All 2nd confirm popup, Unsaved Draft discard popup, Dungeon read-only banner, and Left-Rail SP red-dot badge).
Do NOT modify server files, Excel sheets, WildHunter.csv, or Gear/Craft tab layouts.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, and confirm `EquipmentHudController.client.luau` compiles cleanly without local-register overflow. Report changed files and test summary concisely.
```

## 7. Completion
- **Status**: DONE (`2026-12-17`, Grok 4.7 High)
- Replaced the scrolling Skills list with `SkillTreeView`: 5-hub / 13-node fixed board, PC right inspector, mobile tap-to-inspect drawer, Reset All and unsaved-draft popups, dungeon read-only banner, and the left-rail SP dot.
- `verify.ps1`: `PASS 647/647 (76 files)`. `luau.compile` of `EquipmentHudController.client.luau` succeeded (no local-register overflow). Localization keys unchanged (`387`). Server, Excel, `WildHunter.csv`, and Gear/Craft layouts were not modified.
