# TASK-014: M5-E2b Style 1 Cross-Platform Equipment, Crafting & SkillTree Modal UI + Localization

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Status**: DONE
- **Pillar**: Idle / HackAndSlash / BossAction (Milestone M5-E2b — Cross-Platform Responsive UI, 3-Tab Loadout/Craft/SkillTree Modal, Boss Accessory Loot Popup & EN/KO Localization)

## 1. Goal (1-2 sentences)
Deliver the Style 1 (`Deep Slate Action Pop`) cross-platform `EquipmentHudController` (Left-Middle Menu Rail + 3-tab `Gear` / `Craft` / `Skill Tree` modal over `EquipmentAction` / `EquipmentStateSync`) and boss accessory 3D loot popup in `FieldMobController`, backed by pure `ResponsiveUiRules` anti-overlap tests across all 10 device viewports and full EN+KO localization in `WildHunter.csv`.

## 2. Scope & Files
### Create
- `src/StarterPlayer/StarterPlayerScripts/Client/EquipmentHudController.client.luau` (Style 1 `ResponsiveCanvas` HUD: Left-Middle Menu Rail + 3-tab `ModalShell` for `Gear`, `Craft`, and `Skill Tree`, live total stats & set-bonus summary, feedback toast, and `Localization.onChanged` live refresh)

### Modify
- `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau` — add `EQUIPMENT_HUD` design-unit constants, `EquipmentHudLayout` type, and `ResponsiveUiRules.computeEquipmentHudLayout(metrics)` (100% pure Luau).
- `tests/unit/ResponsiveUiRules.spec.luau` — add cross-device bounds, mobile thumbstick clearance (`bottom <= 0.68 * virtualHeight`), modal safe-box (`<= 1280 x 860`), and zero-overlap assertions for `EQUIPMENT_HUD` against `LOBBY_HUD`, `COMBAT_HUD`, and `DUNGEON_HUD` across all 10 viewports.
- `src/localization/WildHunter.csv` — append EN (`Source`) + KO (`ko`) rows listed in Section 4.2 (preserve UTF-8 BOM!), then run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1 -LocalizationOnly` to regenerate `src/localization/WildHunter.rojo.csv` and `src/ReplicatedStorage/Core/LocalizationKeys.luau`.
- `src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau` — render `body.accessory` inside `onLoot` using `Loot.AccessoryDrop` with localized grade + accessory name and 5-grade `UIThemeTokens.getGradeStyle(gradeId).textHex` color.

### Out of Scope (Do NOT touch)
- Server runtime adapters (`IdleLoopAdapter`, `EquipmentRuntimeAdapter`, `CombatRuntimeAdapter`, `DungeonRuntimeAdapter`, `ServerBootstrap`) and pure server domains (`EquipmentSessionDomain`, `CombatSessionDomain`, `FieldMobDomain`, `DataConfig`).
- `.xlsx` data sheets, `assets/atlases/`, `IdleHudController`, `CombatController`, `DungeonHudController`.

## 3. Mandatory UI & Localization Harness Rules
- **Style 1 SSOT**: Use ONLY `UIThemeTokens`, `UITheme`, `ModalShell`, `PopButton`, `GradeCard`, and `ResponsiveCanvas` (`displayOrder = 25`, `resetOnSpawn = false`, `replaceExisting = true`). NEVER hardcode ad-hoc `Color3.fromRGB(...)` in `EquipmentHudController`.
- **Zero Hardcoded Player-Facing Strings**: Every visible label, button, tab, slot name, stat line, and error toast MUST come from `Localization.getText(LocalizationKeys.*, player, args?)` with `ResponsiveCanvas.fitText(label, maxDesignSize, minDesignSize)` (`maxDesignSize >= 20` design px for body/badges, `24–30` for buttons/stats, `30–36` for headers) and `AutoLocalize = false` (automatically set by `ResponsiveCanvas.fitText`).
- **Bottom-Right Reserved**: NEVER place menu or modal triggers in the Bottom-Right Mobile Jump/Combat Zone (`Y >= 0.66`, `X >= 0.72`). Place the 3-button Menu Rail strictly in the **Left-Middle Rail** (`AnchorPoint(0, 0.5)`, `Position(0, 24, 0.46, 0)`), ending strictly above `Y = 0.68` to clear the mobile thumbstick.
- **3D BillboardGui Rule**: `FieldMobController` loot popups MUST stay stud-scaled (`UDim2.fromScale(...)`) — never pixel offsets.
- **Clean Teardown**: Disconnect all `RBXScriptConnection`s, `Localization.onChanged` unsubscriber, `ModalShell`, `PopButton`, and `GradeCard` handles on `script.Destroying`.

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules.luau` (Pure Luau)
Add exported type, constant table, and pure layout resolver:
```luau
export type EquipmentHudLayout = {
	leftMenuRail: Rect,
	equipmentModal: Rect,
}

ResponsiveUiRules.EQUIPMENT_HUD = {
	edgeMargin = 24,
	leftRailWidth = 220,
	leftRailHeight = 224, -- 3 PopButtons (62px) + 2 gaps (8px) + top/bottom padding (22px)
	leftRailAnchorY = 0.46,
	leftButtonHeight = 62,
	leftButtonGap = 8,
	modalWidth = 1240, -- <= 1280 safe box
	modalHeight = 820, -- <= 860 safe box
}
```
`ResponsiveUiRules.computeEquipmentHudLayout(metrics: CanvasMetrics): EquipmentHudLayout`:
- `leftMenuRail = resolveAnchoredRect(w, h, 0, 0.5, 0, cfg.edgeMargin, cfg.leftRailAnchorY, 0, cfg.leftRailWidth, cfg.leftRailHeight)`
- `equipmentModal = resolveAnchoredRect(w, h, 0.5, 0.5, 0.5, 0, 0.5, 0, cfg.modalWidth, cfg.modalHeight)`

### 4.2 Localization Additions (`src/localization/WildHunter.csv`)
Append these exact keys (`Key,Source,Context,Example,ko`) — keep placeholder names identical across `Source` and `ko`, then run `scripts/sync-content.ps1 -LocalizationOnly`:

| Key | Source (`en-us`) | `ko` |
|---|---|---|
| `Menu.Equipment.Btn` | `Equipment` | `장비` |
| `Menu.Craft.Btn` | `Craft` | `제작` |
| `Menu.Skills.Btn` | `Skills` | `스킬` |
| `Equip.Modal.Title` | `Hunter Loadout` | `헌터 장비` |
| `Equip.Tab.Gear` | `Gear` | `장착` |
| `Equip.Tab.Craft` | `Craft` | `제작` |
| `Equip.Tab.Skills` | `Skill Tree` | `스킬 트리` |
| `Equip.HunterBadge` | `Lv.{level} · SP {sp}` | `Lv.{level} · SP {sp}` |
| `Equip.Stat.Damage` | `DMG {value}` | `공격력 {value}` |
| `Equip.Stat.HP` | `HP {value}` | `체력 {value}` |
| `Equip.Stat.Crit` | `CRIT {pct}%` | `치명타 {pct}%` |
| `Equip.Stat.SetCount` | `{name} ({count}/4)` | `{name} ({count}/4)` |
| `Equip.Stat.NoSets` | `No Active Set` | `활성 세트 없음` |
| `Equip.Btn.Equip` | `Equip` | `장착` |
| `Equip.Btn.Unequip` | `Unequip` | `해제` |
| `Equip.Btn.Equipped` | `Equipped` | `장착 중` |
| `Equip.Btn.Craft` | `Craft` | `제작` |
| `Equip.Btn.Upgrade` | `Upgrade` | `강화` |
| `Equip.Btn.Maxed` | `MAX` | `최대` |
| `Equip.Section.Weapon` | `Weapon` | `무기` |
| `Equip.Section.Armor` | `Armor (8 Parts)` | `방어구 (8부위)` |
| `Equip.Section.Accessories` | `Accessories (5 Slots)` | `장신구 (5슬롯)` |
| `Equip.Section.Materials` | `Materials` | `보유 재료` |
| `Equip.Empty.Slot` | `Empty` | `비어 있음` |
| `Equip.Empty.Inventory` | `Craft or hunt bosses to obtain gear` | `제작하거나 보스를 사냥해 장비를 얻으세요` |
| `Equip.Cost.Gold` | `{amount}G` | `{amount}G` |
| `Equip.Cost.SkillPoint` | `{amount} SP` | `{amount} SP` |
| `Equip.Req.Level` | `Lv.{level}` | `Lv.{level}` |
| `Equip.Rank.Label` | `Rank {rank}/{max}` | `랭크 {rank}/{max}` |
| `Equip.Toast.Crafted` | `Crafted [{grade}] {name}!` | `[{grade}] {name} 제작 완료!` |
| `Equip.Toast.SkillUpgraded` | `Skill Upgraded!` | `스킬 강화 완료!` |
| `Equip.Err.LowLevel` | `Requires higher Hunter Level` | `헌터 레벨이 부족합니다` |
| `Equip.Err.NoGold` | `Not enough Gold` | `골드가 부족합니다` |
| `Equip.Err.NoMats` | `Not enough Materials` | `재료가 부족합니다` |
| `Equip.Err.NoSkillPoints` | `Not enough Skill Points` | `스킬 포인트가 부족합니다` |
| `Equip.Err.Prereq` | `Unlock prerequisite skill first` | `선행 스킬을 먼저 습득하세요` |
| `Equip.Err.ActionFailed` | `Action failed` | `요청을 처리할 수 없습니다` |
| `Slot.Head` | `Head` | `머리` |
| `Slot.Torso` | `Torso` | `몸통` |
| `Slot.Shoulder` | `Shoulder` | `어깨` |
| `Slot.Hands` | `Hands` | `손` |
| `Slot.UpperArm` | `Upper Arm` | `윗팔` |
| `Slot.LowerArm` | `Lower Arm` | `아래팔` |
| `Slot.Legs` | `Legs` | `다리` |
| `Slot.Feet` | `Feet` | `발` |
| `Slot.RingL` | `Ring L` | `반지 L` |
| `Slot.RingR` | `Ring R` | `반지 R` |
| `Slot.EarringL` | `Earring L` | `귀걸이 L` |
| `Slot.EarringR` | `Earring R` | `귀걸이 R` |
| `Slot.Necklace` | `Necklace` | `목걸이` |
| `SkillStat.AttackSpeedPct` | `Attack Speed +{pct}%` | `공격 속도 +{pct}%` |
| `SkillStat.ChargeTimeReducePct` | `Charge Time -{pct}%` | `차지 시간 -{pct}%` |
| `SkillStat.DamagePct` | `Damage +{pct}%` | `공격력 +{pct}%` |
| `SkillStat.DodgeCooldownReducePct` | `Dodge CD -{pct}%` | `회피 쿨타임 -{pct}%` |
| `SkillStat.CriRateAdd` | `Crit Rate +{pct}%` | `치명타 확률 +{pct}%` |
| `SkillStat.GaugeGainPct` | `Gauge Gain +{pct}%` | `게이지 획득 +{pct}%` |
| `Loot.AccessoryDrop` | `[{grade}] {name}!` | `[{grade}] {name} 획득!` |

### 4.3 `src/StarterPlayer/StarterPlayerScripts/Client/EquipmentHudController.client.luau`
1. **Bootstrap & Catalog Loading**:
   - Call `Localization.preloadAsync()`.
   - Wait for `Remotes.EquipmentAction` and `Remotes.EquipmentStateSync` (30s timeout, warn & return safely if missing).
   - Build static catalog once via `EquipmentTableLoader.build(...)` from `TableData.rows(...)` (8 sheets) + grade name keys from `GradeDataSheet`.
   - Fire `EquipmentAction:FireServer("RequestSync")` after connecting `EquipmentStateSync.OnClientEvent`.
2. **Left-Middle Menu Rail (`LeftMenuRail`)**:
   - Anchored strictly via `ResponsiveUiRules.EQUIPMENT_HUD` (`AnchorPoint(0, 0.5)`, `Position(0, 24, 0.46, 0)`, `Size(220, 224)`).
   - Contains 3 `PopButton`s (`Menu.Equipment.Btn` -> `"Gear"`, `Menu.Craft.Btn` -> `"Craft"`, `Menu.Skills.Btn` -> `"Skills"`). Clicking opens the modal directly on that tab (or closes it if already open on the same tab).
3. **3-Tab Modal (`ModalShell`, `1240 × 820`, `displayOrder = 25`)**:
   - **Header**: Title `Equip.Modal.Title`, Badge `Equip.HunterBadge` (`Lv.{hunterLevel} · SP {skillPoints}`).
   - **Top Bar inside `modal.content`**:
     - Left: 3 Tab `PopButton`s (`Equip.Tab.Gear`, `Equip.Tab.Craft`, `Equip.Tab.Skills`; active tab uses `"Action"` or `"Primary"`, inactive uses `"Neutral"`).
     - Right: Compact stat strip (`DMG` via `BigNumberRules.format`, `HP` via `BigNumberRules.format`, `CRIT%`, and active armor set counts `Equip.Stat.SetCount` or `Equip.Stat.NoSets`).
   - **Feedback Toast Strip**:
     - Displays temporary feedback (`~2.5s`) when `EquipmentStateSync` arrives with `lastAction`:
       - `CraftWeapon` / `CraftArmor` success -> `Equip.Toast.Crafted` colored with `UIThemeTokens.getGradeStyle(crafted.gradeId).textHex`.
       - `UpgradeSkillNode` success -> `Equip.Toast.SkillUpgraded` (`AccentEmerald`).
       - Any action `ok == false` -> mapped error key (`HunterLevelTooLow` -> `Equip.Err.LowLevel`, `InsufficientGold` -> `Equip.Err.NoGold`, `InsufficientMaterials` -> `Equip.Err.NoMats`, `InsufficientSkillPoints` -> `Equip.Err.NoSkillPoints`, `MissingPrerequisite` -> `Equip.Err.Prereq`, fallback -> `Equip.Err.ActionFailed`) in `AccentCrimson`.
   - **Tab 1 — `Gear` (Equipped Loadout + Owned Inventory)**:
     - Left column (`ScrollingFrame`): Current equipped summary — `Weapon` (1), `Armor` (8 canonical slots `Head..Feet`), `Accessories` (5 canonical slots `RingL`, `RingR`, `EarringL`, `EarringR`, `Necklace`). Each row shows localized slot name, equipped item name + grade tint (or `Equip.Empty.Slot`), and clicking an equipped row fires `Unequip` (`weaponUid = nil` / `armorUid = nil` / `accessoryUid = nil`).
     - Right column (`ScrollingFrame` + `UIGridLayout` of `GradeCard`s): All owned weapons, armors, and accessories (if empty, show `Equip.Empty.Inventory`). Each card displays 5-grade border/badge (`GradeCard`), localized name, `Equip.Btn.Equipped` or stat summary, and icon via `ItemIconUtil` if available (leaving blank safely if unmapped).
     - Card click behavior:
       - Weapon: if already equipped -> `EquipWeapon({ weaponUid = nil })`, else `EquipWeapon({ weaponUid = weapon.uid })`.
       - Armor: if already equipped in `armor.slot` -> `EquipArmor({ slot = armor.slot, armorUid = nil })`, else `EquipArmor({ slot = armor.slot, armorUid = armor.uid })`.
       - Accessory: if already equipped in any slot -> unequip that slot; else choose target slot (`Ring`: empty `RingL` -> empty `RingR` -> replace `RingL`; `Earring`: empty `EarringL` -> empty `EarringR` -> replace `EarringL`; `Necklace`: `"Necklace"`) and fire `EquipAccessory({ equipSlot = slot, accessoryUid = acc.uid })`.
   - **Tab 2 — `Craft` (Weapons & 8-Part Armor)**:
     - Material strip at top showing `Gold` (`BigNumberRules.format`) + owned crafting materials (`101`, `102`, `105` from `itemsById` with localized names and counts).
     - Recipe `ScrollingFrame`: lists `catalog.weaponList` (4) followed by `catalog.armorList` (16). Each row displays localized recipe name, slot/type tag, `Equip.Req.Level`, gold cost (`Equip.Cost.Gold`), material requirements (`"{itemName} {have}/{need}"`), and a `PopButton` (`Equip.Btn.Craft`) enabled strictly according to `CraftingRules.canCraft(...)`. Clicking fires `CraftWeapon({ templateId = entry.id })` or `CraftArmor({ templateId = entry.id })`.
   - **Tab 3 — `Skill Tree` (10 Nodes)**:
     - Node `ScrollingFrame`: lists `catalog.skillNodeList` (10). Each row displays localized skill name (`node.nameKey`), effect description (`SkillStat.*` formatted with `valuePerRank * math.max(1, rank)` or per-rank bonus), `Equip.Rank.Label` (`Rank {rank}/{max}`), next cost (`Equip.Cost.SkillPoint` or `Equip.Cost.Gold` via `SkillTreeRules.getUpgradeCost(node, rank)`), and a `PopButton` (`Equip.Btn.Maxed` when maxed else `Equip.Btn.Upgrade`) enabled strictly according to `SkillTreeRules.canUpgrade(...)`. Clicking fires `UpgradeSkillNode({ nodeId = node.id })`.

### 4.4 `src/StarterPlayer/StarterPlayerScripts/Client/FieldMobController.client.luau`
- Cache `accessoryNames` (`AccessoryDataSheet`) and `gradeNames` (`GradeDataSheet`) on startup (using the existing `rememberName` pattern).
- Inside `onLoot(payload)`: if `type(body.accessory) == "table"`, read finite integer `templateId` and `gradeId`, resolve localized grade & accessory names, and append a `LootLine` using `LocalizationKeys.Loot_AccessoryDrop` (`{ grade = gradeText, name = accName }`) colored with `UITheme.color(UIThemeTokens.getGradeStyle(gradeId).textHex)`.

## 5. Edge Cases to Cover in Tests
1. `tests/unit/ResponsiveUiRules.spec.luau`:
   - Across all 10 viewports (`667×375`, `844×390`, `915×412`, `1024×768`, `960×540`, `800×600`, `700×700`, `1920×1080`, `2560×1440`, `3840×2160`):
     - `leftMenuRail` and `equipmentModal` stay strictly inside `(virtualWidth, virtualHeight)`.
     - `equipmentModal.w <= 1280` and `equipmentModal.h <= 860`.
     - `leftMenuRail` has **zero overlap** with `topStatus`, `offlineBanner`, `bottomLeftGold`, `rightActionRail`, `mobileJumpZone`, `bottomHotbar`, `touchPad`, `topLeftAction`, and `bossHud`.
     - Mobile thumbstick clearance: `(leftMenuRail.y + leftMenuRail.h) / virtualHeight <= 0.68`.
2. Localization & Content Verification:
   - `python scripts/sync_localization.py --check` passes with 0 missing EN/KO translations and 0 placeholder mismatches.
   - `WildHunter.csv` retains UTF-8 BOM and `WildHunter.rojo.csv` / `LocalizationKeys.luau` are cleanly synced.

## 6. Acceptance Criteria (Automated Tests Only)
- [x] `ResponsiveUiRules.luau` remains 100% pure Luau with `--!strict` (zero Roblox globals).
- [x] `tests/unit/ResponsiveUiRules.spec.luau` verifies `EQUIPMENT_HUD` bounds, thumbstick clearance, and zero overlap across all 10 viewports.
- [x] `src/localization/WildHunter.csv`, `WildHunter.rojo.csv`, and `LocalizationKeys.luau` are synced via `scripts/sync-content.ps1 -LocalizationOnly`.
- [x] `EquipmentHudController.client.luau` uses Style 1 kit (`ResponsiveCanvas`, `ModalShell`, `PopButton`, `GradeCard`, `UITheme`) with zero hardcoded player-facing strings and zero ad-hoc `Color3.fromRGB`.
- [x] `FieldMobController.client.luau` displays localized 5-grade boss accessory drops from `FieldLootNotify`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
