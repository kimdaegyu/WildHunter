# TASK-017: M5-F2b Pen Beast Roster UI, Capture Cage Localization & Tiered 3D Cage Visuals

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Status**: DONE
- **Pillar**: Idle (Milestone M5-F2b — Pen Beast Roster Modal, Capture Cage Rebrand Copy, & Tiered 3D Capture Cage Whitebox/Prefab Visuals)

## 1. Goal (1-2 sentences)
Deliver the Style 1 **Pen Beast Roster** modal (`PenRosterController.client.luau`) wired to TASK-016's server Pen roster actions (`DeployMonster`, `RecallMonster`, `SwapMonster`, `AutoDeployBest`, `ReleaseMonster`), and roll out the **`HUNT & TAME: Wild Beasts`** Capture Cage rebrand across player-facing EN/KO localization (`WildHunter.csv`) and 3D tiered Capture Cage visuals (`Wood -> Iron -> Beast Bone & Rune` with grade aura/smoke seeping through the bars) in `IdleLoopAdapter.luau`.

## 2. Scope & Files
### Create
- `src/StarterPlayer/StarterPlayerScripts/Client/PenRosterController.client.luau`
  - Top-Left `Beasts` quick button (directly below `Dungeons` button) + centered Style 1 `ModalShell` (`1240 × 820`) for managing Deployed Pen Beasts and Tamed Storage (`Deploy`, `Recall`, `Swap`, `Auto Best`, and two-step `Release` confirmation).

### Modify
- `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau`
  - Add `PenRosterHudLayout`, `ResponsiveUiRules.PEN_ROSTER_HUD`, and `ResponsiveUiRules.computePenRosterHudLayout(metrics)`.
- `tests/unit/ResponsiveUiRules.spec.luau`
  - Add multi-device layout test verifying `PEN_ROSTER_HUD.openButton` and `rosterModal` stay inside canvas bounds (`<= 1280 × 860`), clear the mobile thumbstick (`<= 0.68`), and never overlap `lobby`, `combat`, `dungeon`, or `equipment` HUD clusters across all 10 `DEVICES`.
- `src/localization/WildHunter.csv`
  - Rebrand existing player-facing Egg copy to Capture Cage / Tame copy (preserving all internal keys for backward compatibility) and add `Menu.Beasts.Btn` + `Pen.*` keys (EN + KO).
  - Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` so `src/localization/WildHunter.rojo.csv` and `src/ReplicatedStorage/Core/LocalizationKeys.luau` stay in sync.
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
  - Replace the Stage-1 `EggVisual` sphere with a **Tiered 3D Capture Cage** (`Wood -> Iron -> Heavy Iron -> Beast Bone & Rune -> Sovereign Bone & Rune` per `docs/ASSET_SPEC.md` Section 1.2) featuring vertical bars, grade-colored `PointLight`, and aura/smoke `ParticleEmitter`s seeping between the bars (and cloning `ServerStorage.Prefabs.CaptureCage_G<1..5>` when present in Stage 2).

### Out of Scope (Do NOT touch)
- Pure domain/combat rules (`PenIdleRules`, `IdleSessionDomain`, `LobbyPvpRules`, `CombatSessionDomain`, `DataConfig`).
- `CombatRuntimeAdapter`, `CombatController`, `DungeonRuntimeAdapter`, `DungeonHudController`, `EquipmentRuntimeAdapter`, `EquipmentHudController`, `IdleHudController`, `RemoteNames.luau`, or any `.xlsx` data sheets.
- Internal legacy keys/identifiers (`EggDataSheet.xlsx`, `penEggs`, `EggSlot_1..4`, `PlaceStarterEgg`, `HatchEgg`, `Egg.ForestEgg.Name` key name) — keep intact for DataStore v2 save compatibility.

## 3. Architecture & UI Constraints
- Every created/modified Luau file MUST begin with `--!strict` and pass `stylua` + `selene` with zero warnings.
- **Zero Hardcoded UI Strings**: Every label, button, badge, and toast in `PenRosterController.client.luau` MUST come from `ReplicatedStorage.Core.Localization` + `LocalizationKeys` and re-render on `Localization.onChanged`.
- **Style 1 Visual System Only**: Use `UIThemeTokens`, `UITheme`, `ModalShell`, `GradeCard`, `PopButton`, `ResponsiveCanvas` (`displayOrder = 25`), and `MonsterIconUtil`. Never hardcode ad-hoc `Color3.fromRGB(...)` in `PenRosterController.client.luau`.
- **Single Source of Truth for Per-Beast Gold/s**: Compute each beast's passive rate via `PenIdleRules.getMonsterGoldPerSec(monster, penConfig, snapshot.penLevel)` using `TableData.rows("MonsterDataSheet" | "GradeDataSheet" | "FacilityUpgradeDataSheet")` and format via `BigNumberRules.format`.
- **No Unnecessary Rebuilds**: Only rebuild `GradeCard` grids when the roster signature (`penLevel`, `penSlotsMax`, deployed list, inventory list, `swapDeployedUid`, `confirmReleaseUid`, or locale) changes; update summary/toast cheaply on 1s ticks.
- **Clean Teardown**: Disconnect all `RBXScriptConnection`s, stop `Localization.onChanged`, destroy all `PopButton` / `GradeCard` / `ModalShell` handles and `canvas` on `script.Destroying`.

## 4. Specification & Contracts

### 4.1 `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau`
Add exported type, config table, and pure layout function:
```luau
export type PenRosterHudLayout = {
	openButton: Rect,
	rosterModal: Rect,
}

-- Top-left Beasts menu button directly beneath DUNGEON_HUD.topLeftAction (y = 14..70),
-- plus the centered Pen Beast Roster modal (<= 1280 x 860 safe box).
ResponsiveUiRules.PEN_ROSTER_HUD = {
	topLeftMarginX = 24,
	topLeftMarginY = 82, -- 12px gap below DungeonHud topLeftAction (14 + 56 + 12)
	topLeftWidth = 220,
	topLeftHeight = 56,
	modalWidth = 1240,
	modalHeight = 820,
}

function ResponsiveUiRules.computePenRosterHudLayout(metrics: CanvasMetrics): PenRosterHudLayout
```
- `openButton`: anchored `(0, 0)` at `posScale = (0, 0)`, `posOffset = (topLeftMarginX, topLeftMarginY)`, `size = (topLeftWidth, topLeftHeight)`.
- `rosterModal`: anchored `(0.5, 0.5)` at `posScale = (0.5, 0.5)`, `posOffset = (0, 0)`, `size = (modalWidth, modalHeight)`.

### 4.2 `src/localization/WildHunter.csv` (Rebrand + Pen Roster Keys)
1. **Update existing player-facing strings (keep exact `Key` names)**:
   | Key | `Source` (`en-us`) | `ko` |
   |---|---|---|
   | `Egg.ForestEgg.Name` | `Forest Wood Cage` | `숲의 나무 포획 케이지` |
   | `Egg.CavernEgg.Name` | `Cavern Iron Cage` | `동굴의 철제 포획 케이지` |
   | `Egg.WyvernBossEgg.Name` | `Wyvern Bone-Rune Cage` | `와이번 뼈·룬 포획 케이지` |
   | `Hud.PlaceEgg.Btn` | `Place Cage` | `케이지 배치` |
   | `Hud.HatchEgg.Btn` | `Tame Beast` | `괴수 길들이기` |
   | `Hud.EggQueue` | `Cages {count}/{max}` | `케이지 {count}/{max}` |
   | `Prompt.HatchEgg` | `Open Cage (Tame)` | `케이지 열기 (길들이기)` |
   *(Keep `Loot.EggToPen` / `Loot.EggPenFull` as-is — they already interpolate `{name}` dynamically!)*

2. **Add new Pen Roster localization keys**:
   | Key | `Source` (`en-us`) | `ko` |
   |---|---|---|
   | `Menu.Beasts.Btn` | `Beasts` | `괴수 관리` |
   | `Pen.Modal.Title` | `Pen Beast Roster` | `울타리 괴수 관리` |
   | `Pen.Modal.Badge` | `{deployed}/{max} · Bag {bag}` | `배치 {deployed}/{max} · 보관 {bag}` |
   | `Pen.Summary.GoldRate` | `Pen Income: +{amount}/s` | `울타리 수익: +{amount}/초` |
   | `Pen.Btn.AutoBest` | `Auto Best` | `최적 자동 배치` |
   | `Pen.Btn.Deploy` | `Deploy` | `배치` |
   | `Pen.Btn.Recall` | `Recall` | `회수` |
   | `Pen.Btn.Swap` | `Swap` | `교체` |
   | `Pen.Btn.CancelSwap` | `Cancel Swap` | `교체 취소` |
   | `Pen.Btn.Release` | `Release` | `방생` |
   | `Pen.Btn.ConfirmRelease` | `Confirm?` | `정말 방생?` |
   | `Pen.SwapBanner.Label` | `Select a stored beast to swap with {name}` | `{name}와(과) 교체할 보관 괴수를 선택하세요` |
   | `Pen.Section.Deployed` | `Deployed Beasts ({count}/{max})` | `배치된 괴수 ({count}/{max})` |
   | `Pen.Section.Inventory` | `Tamed Storage ({count})` | `보관 중인 괴수 ({count})` |
   | `Pen.Empty.Deployed` | `Open Capture Cages to tame beasts for your Pen` | `포획 케이지를 열어 울타리에 배치할 괴수를 길들이세요` |
   | `Pen.Empty.Inventory` | `No extra tamed beasts in storage` | `보관 중인 추가 괴수가 없습니다` |
   | `Pen.Toast.Deployed` | `Beast deployed to Pen!` | `괴수를 울타리에 배치했습니다!` |
   | `Pen.Toast.Recalled` | `Beast recalled to storage` | `괴수를 보관함으로 회수했습니다` |
   | `Pen.Toast.Swapped` | `Beasts swapped!` | `괴수 배치를 교체했습니다!` |
   | `Pen.Toast.AutoBestApplied` | `Best Gold/sec lineup deployed!` | `최고 수익 조합으로 자동 배치했습니다!` |
   | `Pen.Toast.AutoBestNoChange` | `Already using the best lineup` | `이미 최고 수익 조합으로 배치되어 있습니다` |
   | `Pen.Toast.Released` | `Beast released` | `괴수를 방생했습니다` |
   | `Pen.Err.PenFull` | `Pen slots are full — Recall or Swap first` | `울타리 슬롯이 가득 찼습니다 — 먼저 회수하거나 교체하세요` |
   | `Pen.Err.ActionFailed` | `Could not update Pen roster` | `울타리 배치를 변경할 수 없습니다` |

3. Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` after editing `WildHunter.csv`.

### 4.3 `src/StarterPlayer/StarterPlayerScripts/Client/PenRosterController.client.luau`
1. **Remotes & Canvas**:
   - Wait for `ReplicatedStorage[RemoteNames.Folder]` -> `RemoteNames.IdleAction` and `RemoteNames.IdleStateSync`.
   - Create `ResponsiveCanvas.create(playerGui, "WildHunterPenRosterHud", { displayOrder = 25, resetOnSpawn = false, replaceExisting = true })`.
   - Top-Left `Beasts` PopButton (`variant = "Reward"`, anchored `(0, 0)` at `UDim2.fromOffset(hud.topLeftMarginX, hud.topLeftMarginY)`, size `UDim2.fromOffset(hud.topLeftWidth, hud.topLeftHeight)`), toggling `modal:open()` / `modal:close()`.
   - Centered `ModalShell` (`width = hud.modalWidth`, `height = hud.modalHeight`), clearing `swapDeployedUid` and `confirmReleaseUid` whenever closed (`onClose`).
2. **Modal Layout (`1240 × 820` content area)**:
   - **Summary Bar (top, `height = 68`)**:
     - Left: `Pen Income: +{amount}/s` (`goldPerSec` formatted via `BigNumberRules.format`).
     - Center: Transient Toast Pill (`2.5s` auto-hide via incrementing token) showing action feedback (`Pen.Toast.*` / `Pen.Err.*`).
     - Right: `Auto Best` PopButton (`variant = "Action"`, fires `IdleAction:FireServer("AutoDeployBest")`).
   - **Swap Banner (optional strip, `height = 46`, visible only when `swapDeployedUid ~= nil`)**:
     - Shows `Pen.SwapBanner.Label` with the selected deployed beast's localized name + `Cancel Swap` PopButton (`variant = "Neutral"`).
   - **Two Sections** (stacked vertically inside `content`, or left/right split — vertical stack with `Deployed` ~42% height and `Inventory` ~58% height keeps wide horizontal `GradeCard` grids super readable on both mobile and PC):
     - **Section 1 — Deployed Beasts**: Header `Pen.Section.Deployed` + `ScrollingFrame` with `UIGridLayout` (card container ~`200 × 278` holding a `GradeCard` + compact 2-button bottom action row):
       - `GradeCard` displays grade badge, `MonsterIconUtil.apply(card.iconImage, monster.monsterId)`, localized monster name, and `Hud.GoldPerSec` (`+{amount}/s` via `PenIdleRules.getMonsterGoldPerSec`).
       - Action row: `Recall` (`variant = "Neutral"`, fires `RecallMonster` with `{ monsterUid = monster.uid }`) + `Swap` (`variant = "Action"`, toggles `swapDeployedUid = monster.uid`; disabled or omitted if `#inventoryMonsters == 0`).
       - Highlight selected deployed card when `swapDeployedUid == monster.uid` (e.g., button switches to `Cancel Swap` / `"Danger"`).
     - **Section 2 — Tamed Storage**: Header `Pen.Section.Inventory` + `ScrollingFrame` with `UIGridLayout` (same card container sizing):
       - Sort displayed inventory cards deterministically by `goldPerSec DESC -> gradeId DESC -> monsterId DESC -> uid ASC` (pure display sort; does not mutate raw snapshot).
       - If `swapDeployedUid ~= nil`: primary CTA is `Swap` (`variant = "Primary"`, fires `SwapMonster` with `{ deployedUid = swapDeployedUid, inventoryUid = monster.uid }` and clears `swapDeployedUid`).
       - Otherwise:
         - `Deploy` (`variant = "Primary"`, fires `DeployMonster` with `{ monsterUid = monster.uid }`; visually muted / `Neutral` when `#deployedMonsters >= penSlotsMax`).
         - Two-step `Release` (`variant = "Danger"`): first click sets `confirmReleaseUid = monster.uid` (label switches to `Pen.Btn.ConfirmRelease`, auto-resets after `4.0s` via token); second click while confirmed fires `ReleaseMonster` with `{ monsterUid = monster.uid }` and clears `confirmReleaseUid`.
3. **Action Feedback Handling (`IdleStateSync`)**:
   - Only trigger toast when `type(payload.lastAction) == "string"` (periodic 1s ticks omit `lastAction` and MUST NOT trigger or clear an active toast).
   - Map responses cleanly:
     - `DeployMonster` + `actionOk == true` -> `Pen.Toast.Deployed`
     - `DeployMonster` + `actionReason == "PenFull"` -> `Pen.Err.PenFull`
     - `RecallMonster` + `actionOk == true` -> `Pen.Toast.Recalled`
     - `SwapMonster` + `actionOk == true` -> `Pen.Toast.Swapped` (also clears `swapDeployedUid`)
     - `AutoDeployBest` + `actionOk == true` + `actionChanged == true` -> `Pen.Toast.AutoBestApplied`
     - `AutoDeployBest` + `actionOk == true` + `actionChanged ~= true` -> `Pen.Toast.AutoBestNoChange`
     - `ReleaseMonster` + `actionOk == true` -> `Pen.Toast.Released` (also clears `confirmReleaseUid`)
     - Any other `actionOk == false` -> `Pen.Err.ActionFailed`.
   - If `swapDeployedUid` is no longer in `deployedMonsters` (or `confirmReleaseUid` no longer in `inventoryMonsters`) after a sync, clear the stale selection automatically.

### 4.4 `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau` (Tiered 3D Capture Cage Visual)
Replace the single sphere `makeTokenPart("EggVisual", ...)` inside `refreshVisuals` with `buildCaptureCageVisual(gradeId: number, gradeColor: Color3, baseCFrame: CFrame, ready: boolean, parent: Instance): BasePart`:
1. **Stage-2 Prefab Hook First**: Check `ServerStorage:FindFirstChild("Prefabs")` for `"CaptureCage_G" .. tostring(math.clamp(gradeId, 1, 5))` (`Model` with `PrimaryPart`). If present, clone, pivot to `baseCFrame * CFrame.new(0, 1.5, 0)`, parent to `parent`, and return its `PrimaryPart`.
2. **Stage-1 Procedural Whitebox Capture Cage** (`Model` named `"CaptureCage"` with invisible/anchored `CageCore` `BasePart` at center for nameplate/prompt + VFX):
   - **Base & Roof Frame + Corner Posts + Vertical Bars** (`CanCollide = false`, `CanTouch = false`, `Anchored = true`):
     - `gradeId <= 1` (**Common — Wood**): `Enum.Material.Wood`, warm timber color `(138, 96, 56)`, thinner wooden bars.
     - `gradeId == 2` (**Rare — Iron**): `Enum.Material.Metal`, forged iron `(78, 86, 98)`, iron bars.
     - `gradeId == 3` (**Epic — Heavy Forged Iron & Chain**): `Enum.Material.DiamondPlate` / `Metal`, dark steel `(46, 52, 66)`, thicker bars + horizontal iron band.
     - `gradeId == 4` (**Legendary — Beast Bone & Rune**): `Enum.Material.Slate` ivory bone `(224, 212, 186)` bars + `Neon` golden (`gradeColor`) rune corner inlays.
     - `gradeId >= 5` (**Mythic — Sovereign Bone & Abyssal Rune**): `Enum.Material.Slate` charred bone `(64, 54, 62)` bars + `Neon` crimson (`gradeColor`) glowing rune inlays + inner glowing rune core.
   - **Aura & Smoke Seeping Through Bars** (attached to `VFX_Origin` inside `CageCore`):
     - `Smoke` `ParticleEmitter`: wispy smoke (`Transparency` fading `0.45 -> 1`, gentle outward/upward velocity so smoke drifts out through the bars), tinted subtly toward `gradeColor` (minimal for Grade 1, scaling up in `Rate` and `Size` from Grade 2 → Grade 5).
     - `Aura` `ParticleEmitter` (for `gradeId >= 2` or `ready == true`): grade-colored glowing motes (`LightEmission = 0.8`) drifting outward from inside the cage; boost rate when `ready == true`.
     - `PointLight` inside `CageCore` (`Color = gradeColor`, brightness & range scale with `gradeId` and increase when `ready == true`).
   - Attach `Nameplate` (`BillboardGui`, stud-scaled `5.5 × 1.5`) and `HatchPrompt` (when `ready == true`) to the returned `CageCore` part, preserving existing prompt trigger & `RequestGate` behavior.

## 5. Edge Cases to Verify
- `ResponsiveUiRules.spec.luau` confirms `PEN_ROSTER_HUD.openButton` and `rosterModal` never clip or overlap any Lobby, Combat, Dungeon, or Equipment HUD rect across all 10 device profiles (`667×375` through `3840×2160`).
- Empty deployed list / empty inventory list renders localized empty-state labels cleanly without errors.
- Two-step `Release` confirmation resets automatically on timeout, modal close, or when clicking another beast's `Release` button.
- Stale `swapDeployedUid` / `confirmReleaseUid` clears cleanly if the beast disappears on an incoming `IdleStateSync`.
- Periodic 1s `IdleStateSync` ticks (without `lastAction`) do NOT re-trigger toasts or reset scroll position when the roster signature is unchanged.
- `IdleLoopAdapter` handles unknown/nil `gradeId` gracefully (clamped to `1..5`) and cleans up all Capture Cage parts/emitters when `clearPlot` runs.

## 6. Acceptance Criteria (Automated Tests Only)
- [x] `ResponsiveUiRules.luau` exports `PEN_ROSTER_HUD` and `computePenRosterHudLayout`, and `tests/unit/ResponsiveUiRules.spec.luau` verifies zero overlap on all 10 devices.
- [x] `src/localization/WildHunter.csv` is updated and synced (`WildHunter.rojo.csv` + `LocalizationKeys.luau`) with zero missing EN/KO translations or placeholder mismatches.
- [x] `PenRosterController.client.luau` is implemented with `--!strict`, Style 1 components (`ModalShell`, `GradeCard`, `PopButton`), `MonsterIconUtil`, `PenIdleRules.getMonsterGoldPerSec`, zero hardcoded strings, and clean teardown.
- [x] `IdleLoopAdapter.luau` builds tiered 3D Capture Cages (`Wood -> Iron -> Beast Bone & Rune` with aura/smoke through bars) and supports `ServerStorage.Prefabs.CaptureCage_G<1..5>`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
