# TASK-073: 14-Slot Equipment HUD, Stage Clamping (`+N 초과`) UI & Diablo Balance Simulation

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: HackAndSlash / BossAction / Idle

## 1. Goal (1-2 sentences)
Upgrade `EquipmentHudController` to display the 14-slot Diablo gear loadout (`Weapon` + 8 Armor + 5 Accessories incl. `Charm`), item affix detail inspector with Lock/Dismantle controls, a unified 11-stat summary panel highlighting staged levels (`Lv.X/MAX`, active MAX perks, and crimson `"+N 초과"` excess-point warnings), and the revamped `E`/`R` unlock SkillTree tab — backed by pure UI formatting rules (`EquipmentUiRules.luau`) and a deterministic Lune balance simulation (`tests/sim/DiabloFarmingBalance.spec.luau`).

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/EquipmentUiRules.luau` *(new pure Luau UI formatter: 7 staged stat rows with `StageBadgeStatus`, 4 continuous stat formatting with DR% & Crit cap badge, affix sorting & classification, SkillTree section grouping)*
- `tests/unit/EquipmentUiRules.spec.luau` *(new)*
- `tests/sim/DiabloFarmingBalance.spec.luau` *(new deterministic Lune sim validating 14-slot Diablo drop curves, Boss EHP/Defense+Lifesteal survival, and Pen gold/mastery clamping bounds)*
- `src/StarterPlayer/StarterPlayerScripts/Client/EquipmentHudController.client.luau` *(parse `affixes`, `locked`, `totalStats.defense`, `totalStats.defenseDmgMult`, `totalStats.stages`, `dismantleResult`, `inventoryFull` from server snapshot; render 14-slot loadout, affix detail inspector + Lock/Dismantle actions, 11-stat summary with `"+N 초과"` & `MAX` perk indicators, `N / 200` bag counter, and grouped SkillTree tab with `Hunter Lv.X` requirements)*
- `src/localization/WildHunter.csv` *(add new EN + KO HUD strings and run `scripts/sync-content.ps1` to regenerate `WildHunter.rojo.csv` and `LocalizationKeys.luau`)*

### Out of Scope (Do NOT touch)
- `DataConfig.luau`, `EquipmentAffixRules.luau`, `EquipmentDropRules.luau`, `SkillTreeRules.luau`, or any Server Domain / Server Adapter (`TASK-068..072`).
- `CombatController.client.luau` or Combat HUD bottom-right touch button layout (`Y >= 0.66` reserved per `docs/UI_GUIDELINES.md`).

## 3. Reference (Optional — KDS Reuse)
- Follow `docs/UI_GUIDELINES.md` and skill `responsive-roblox-ui`:
  - Keep everything inside `EquipmentHudController`'s existing `ResponsiveCanvas` (`1920 × 1080` virtual canvas) and `ModalShell` (`hud.modalWidth × hud.modalHeight`, strictly within `1280 × 860` design pixels).
  - Never hardcode player-facing strings — use `Localization.getText` + `LocalizationKeys` (`AutoLocalize = false` via `ResponsiveCanvas.fitText`).
  - Minimum design font size `>= 20` on `makeLabel` / `ResponsiveCanvas.fitText`.
- Follow `tests/sim/EquipmentBuilds.spec.luau` for reading `.txt` tables from `src/ReplicatedStorage/Shared/Table/` via `@lune/fs` + `CsvParser`.

## 4. Specification & Data Contracts

### 4.1 Pure UI Formatter (`src/ReplicatedStorage/Shared/Rules/EquipmentUiRules.luau`)
100% pure Luau (`--!strict`, zero Roblox engine globals):
```luau
export type StageBadgeStatus = "Inactive" | "Growing" | "Max" | "Excess"
export type AffixDisplayKind = "Fixed" | "RandomContinuous" | "Staged"
export type SkillBranchId = "Skill1" | "Skill2" | "Utility"

export type StageDisplayRow = {
	statKey: EquipmentAffixRules.StagedStatKey,
	effectiveLevel: number,
	maxLevel: number,
	totalPoints: number,
	excessPoints: number,
	effectValue: number,
	status: StageBadgeStatus, -- Inactive (0), Growing (1..max-1), Max (==max, excess==0), Excess (totalPoints > max)
	maxPerkActive: boolean,
	pipsText: string, -- e.g. "■ ■ □" for Lv.2/3, "■ ■ ■ ■ ■" for Lv.5/5
}

export type ContinuousSummary = {
	attackText: string,       -- BigNumberRules.format(totalStats.damage)
	maxHpText: string,        -- BigNumberRules.format(totalStats.hp)
	critRatePctText: string,  -- e.g. "5.0%", "80.0%"
	critCapped: boolean,      -- true when criRate >= (critRateCap or 0.80) - 1e-6
	defenseText: string,      -- BigNumberRules.format(totalStats.defense)
	defenseDrPctText: string, -- e.g. "0.0%", "50.0%" from (1 - defenseDmgMult) * 100
}

export type SortedAffixLine = {
	statKey: string,
	value: number,
	isFixed: boolean,
	kind: AffixDisplayKind,
	isPercent: boolean,       -- true for CritRate
}
```
Required pure functions:
1. `EquipmentUiRules.STAGED_ORDER`: canonical 7-element array `{ "Focus", "MoveSpeed", "EvadeDistance", "EnergyGain", "SkillHealBonus", "EnclosureGoldRate", "DummyMasteryRate" }`.
2. `EquipmentUiRules.buildStageRows(stages: EquipmentStatsRules.StageMap?): { StageDisplayRow }`:
   - Always returns all 7 rows in `STAGED_ORDER` even if `stages` is nil or partially populated (falling back to `EquipmentAffixRules.getStagedStatSpec(statKey)` for `maxLevel`, `0` points, `status = "Inactive"`).
   - `status`: `"Inactive"` if `totalPoints <= 0`; `"Excess"` if `excessPoints > 0` (i.e., `totalPoints > maxLevel`); `"Max"` if `effectiveLevel >= maxLevel and excessPoints == 0`; else `"Growing"`.
   - `pipsText`: space-separated `"■"` (`effectiveLevel` times) and `"□"` (`maxLevel - effectiveLevel` times).
3. `EquipmentUiRules.formatContinuousSummary(totalStats: EquipmentStatsRules.TotalStats?, critRateCap: number?): ContinuousSummary`:
   - Formats `AttackPower`, `MaxHP`, `Defense` via `BigNumberRules.format(...)`.
   - Computes `drPct = math.clamp((1 - defenseDmgMult) * 100, 0, 100)` formatted with 1 decimal place (`string.format("%.1f%%", drPct)`).
   - Formats `CritRate` as `string.format("%.1f%%", math.clamp(criRate * 100, 0, 100))` and sets `critCapped = criRate >= (critRateCap or 0.80) - 1e-6`.
4. `EquipmentUiRules.sortAffixesForTooltip(affixes: { EquipmentAffixRules.AffixEntry }?): { SortedAffixLine }`:
   - Does NOT mutate caller table.
   - Classifies each affix:
     - `isFixed == true` -> `kind = "Fixed"` (sort group `1`)
     - non-fixed continuous (`AttackPower`, `CritRate`, `MaxHP`, `Defense`) -> `kind = "RandomContinuous"` (sort group `2`)
     - staged stat (`EquipmentAffixRules.isStagedStat(statKey)`) -> `kind = "Staged"` (sort group `3`)
   - Deterministic tie-breaking within each group by canonical stat order (or lexicographical `statKey`), then descending `value`.
5. `EquipmentUiRules.classifySkillBranch(statType: string): SkillBranchId`:
   - `Skill1Unlock | Skill1MoveDistPct | Skill1CooldownReducePct | Skill1DamagePct` -> `"Skill1"`
   - `Skill2Unlock | Skill2RangePct | Skill2CooldownReducePct | Skill2DamagePct` -> `"Skill2"`
   - Everything else (`DodgeCooldownReducePct | PartBreakPct | StunPct | MagicFindPct`) -> `"Utility"`.

### 4.2 `EquipmentHudController.client.luau` Updates
1. **Snapshot Parsing Upgrade** *(matching server `EquipmentSessionDomain.buildSnapshot` & `EquipmentRuntimeAdapter.fireResult`)*:
   - Parse `affixes` (`{ { statKey, value, isFixed? } }`) and `locked: boolean` on every weapon, armor, and accessory in `readWeapons` / `readArmors` / `readAccessories`.
   - Parse `totalStats.defense`, `totalStats.defenseDmgMult`, and `totalStats.stages` in `readStats`.
   - Parse `dismantleResult` (`dismantledUids`, `goldGained`) and `inventoryFull` in `readSync`; handle `"EquipmentInventoryFull"` and `"NothingToDismantle"` cleanly in `errorKey(reason)` and `presentToast(view)`.
   - Read `EquipInventoryMaxTotal` (default `200`) and `CritRateCap` (default `0.80`) from `TableData.rows("ConstDataSheet")`.
2. **14-Slot Loadout + 11-Stat Summary Panel (Left Column of Gear Tab)**:
   - Top of Left Scroll (or dedicated summary block inside `equippedScroll`):
     - **4 Continuous Stats**: `AttackPower`, `CritRate` (with `MAX` badge when `critCapped`), `MaxHP`, `Defense` (`Defense (XX.X% DR)`), plus active **Armor Set** count badges (`2/4`, `4/4`).
     - **7 Staged Stats** (from `EquipmentUiRules.buildStageRows(snapshot.totalStats.stages)`): localized `Stat.<StatKey>` label, segmented pips (`■ ■ □`), `Lv.X/MAX`, emerald `MAX` perk badge when `maxPerkActive`, and **crimson `"+N 초과"` / `"+N Excess"`** warning text when `status == "Excess"`.
   - Below Summary: **14 Equipped Slots** (`Weapon` + 8 Armor `Head / Shoulder / Torso / Bracers / Hands / Belt / Legs / Feet` + 5 Accessories `Necklace / Earring / RingL / RingR / Charm`), showing 5-grade color border/text (`UIThemeTokens.getGradeStyle(gradeId)`), lock badge if locked, and click-to-inspect (selecting it in the Detail Inspector; clicking Equip/Unequip in the Inspector or row un-equips cleanly).
3. **Inventory Grid + Bag Counter + Item Detail Inspector (Right Column of Gear Tab)**:
   - **Inventory Header Bar**:
     - Capacity counter (`{count} / {max}`, e.g. `42 / 200`, tinted amber/crimson when `>= 90%` full).
     - Category filter chips (`All` / `Weapon` / `Armor` / `Accessory`) + **Batch Dismantle** button (`Dismantle <= Rare` on the active category — fires `EquipmentAction` `"DismantleGearByGrade"` `{ category = activeCategory, maxGradeId = 2 }`; disabled or prompts selecting a specific category when filter is `All`, or defaults to dismantling the selected item's category without violating `RequestGate`).
   - **Item Detail Inspector Panel** (compact panel above or below the inventory grid, showing the currently selected owned/equipped item):
     - Shows item title (colored by grade), grade badge, slot label, lock state, and sorted affix lines from `EquipmentUiRules.sortAffixesForTooltip(item.affixes)`:
       - `Fixed` -> `[Fixed]` / `[고정]` in emerald/white
       - `RandomContinuous` -> sky-blue (`#7DD3FC`)
       - `Staged` -> `+1` / `+2` in gold (`#FACC15`)
       - Legacy items with nil/empty `affixes`: fall back to showing template base stats cleanly.
     - Action buttons wired directly to existing `EquipmentRuntimeAdapter` remotes (zero server changes):
       - **Equip / Unequip** (`EquipWeapon` / `EquipArmor` / `EquipAccessory`)
       - **Lock / Unlock** (`SetGearLocked` `{ category, uid, locked = not item.locked }`)
       - **Dismantle** (`DismantleGear` `{ category, uids = { uid } }`, disabled when equipped or locked)
   - Clicking an inventory card selects it in the Detail Inspector (and clicking Equip/Unequip toggles equip cleanly without accidental clicks).
4. **Revamped SkillTree Tab (`buildSkills`)**:
   - Group nodes into 3 localized section headers using `EquipmentUiRules.classifySkillBranch(node.statType)`:
     - `Skill1 (E)` branch
     - `Skill2 (R)` branch
     - `Hunter Utility` branch
   - Show required `Hunter Lv.X` (`node.unlockHunterLv`) lock indicator when `snapshot.hunterLevel < node.unlockHunterLv`, current rank (`rank / maxRank`), effect value, and upgrade cost.
5. **Localization (`src/localization/WildHunter.csv`)**:
   - Add EN (`Source`) + KO (`ko`) keys for all new HUD labels (e.g. `Equip.Stat.Defense`, `Equip.Stat.CritCapTag`, `Equip.Stage.Level`, `Equip.Stage.MaxPerk`, `Equip.Stage.Excess`, `Equip.Affix.FixedTag`, `Equip.Bag.Capacity`, `Equip.Btn.Lock`, `Equip.Btn.Unlock`, `Equip.Btn.Dismantle`, `Equip.Btn.DismantleRare`, `Equip.Filter.All`, `Equip.Section.Stats`, `Equip.Section.Stages`, `Equip.SkillBranch.Skill1`, `Equip.SkillBranch.Skill2`, `Equip.SkillBranch.Utility`, `Equip.Err.InventoryFull`, `Equip.Err.NothingToDismantle`, `Equip.Toast.Dismantled`, `Equip.Detail.SelectHint`).
   - Run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` so `WildHunter.rojo.csv` and `LocalizationKeys.luau` stay 100% synced and pass localization audit.

### 4.3 Deterministic Balance Simulation (`tests/sim/DiabloFarmingBalance.spec.luau`)
Use a seeded deterministic PRNG (e.g. LCG/xorshift — NEVER `math.random()`) and load real `.txt` tables from `src/ReplicatedStorage/Shared/Table/` via `@lune/fs` + `CsvParser`:
1. **Diablo Loot Curve (500 Field Mob Kills + 30 Boss Kills)**:
   - Run `EquipmentDropRules.rollDrops` over 500 field kills (floor 1..15 sweep) and 30 boss kills (boss 101).
   - Assert:
     - All 3 categories (`Weapon`, `Armor`, `Accessory`) and all 14 equippable slot kinds (including `Belt`, `Bracers`, `Earring`, `Charm`) appear across the drop stream.
     - `magicFindBonus = 0.50` strictly increases Legendary+Mythic (`gradeId >= 4`) share vs `magicFindBonus = 0`, while field Mythic (`gradeId == 5`) drop share stays bounded (`<= 15%` of dropped items).
     - Dismantling unwanted dropped gear via `EquipmentSessionDomain.dismantleGearByMaxGrade` refunds Gold + Materials and funds Target Crafting (`EquipmentSessionDomain.craftWeapon` / `craftArmor`) cleanly without NaN/Inf.
2. **Boss EHP & Lifesteal Survival Check**:
   - Compare a Tier-1 Common starter loadout vs a Tier-2/3 Legendary defensive loadout (`Defense` + `MaxHP` + `SkillHealBonus` Lv.3) against repeated boss heavy hits (`rawDamage = 150`..`300`) using `EquipmentStatsRules.computeTotalStats` + `CombatSessionDomain.resolvePlayerIncomingDamage` + `CombatSessionDomain.computeSpecialHealAndShield`:
     - Verify `Defense` mitigation (`K = 250`) stays strictly bounded (`defenseDmgMult >= 0.25`, i.e., `<= 75% DR`, never invincible) and produces strictly higher EHP than starter gear.
     - Verify `SkillHealBonus` Lv.3 `Special (Q)` lifesteal + `50%` overheal shield (capped at `25% MaxHP`, `8s` expiry) meaningfully extends survival rounds without granting infinite immortality (boss lethal sequence still reduces HP over sustained hits).
3. **Idle Economy Clamping Bound**:
   - Build a 14-slot loadout deliberately stacking excessive `EnclosureGoldRate` (> 5 pts) and `DummyMasteryRate` (> 5 pts) affixes across accessories/armor:
     - Verify `EquipmentStatsRules.computeTotalStats` clamps `effectiveLevel == 5` with `excessPoints > 0`, `effectValue == 0.50`, `maxPerkActive == true`.
     - Verify `PenIdleRules.accrueGold` over `24h` offline caps strictly at `15h` (`12h * 1.25`) with `1.50x` GPS (never exceeding `1.50 * 1.25 = 1.875x` baseline 12h offline yield) and stays finite.
     - Verify `MasteryRules.applyDummyHit` scales strictly by `1.50x` (never unbounded) even with `> 5` stacked points.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `tests/unit/EquipmentUiRules.spec.luau` verifies:
  1. All 4 `StageBadgeStatus` states (`Inactive`, `Growing`, `Max`, `Excess`), canonical 7-row order, and `pipsText`.
  2. `formatContinuousSummary` (`BigNumber` formatting, `Defense` DR% string, `CritRate` 80% cap badge).
  3. `sortAffixesForTooltip` ordering (`Fixed` -> `RandomContinuous` -> `Staged`), percent flag on `CritRate`, and zero input mutation.
  4. `classifySkillBranch` mapping for all 12 `SkillTreeDataSheet` stat types.
- [x] `tests/sim/DiabloFarmingBalance.spec.luau` passes all 3 deterministic balance simulations cleanly.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` and `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` both exit 0 (including localization audit & zero hardcoded UI strings).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `tests/sim/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-073.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope (no Server Adapter, DataConfig, or CombatController edits).
Use the existing EquipmentAction remotes (SetGearLocked, DismantleGear, DismantleGearByGrade, EquipWeapon, EquipArmor, EquipAccessory, CraftWeapon, CraftArmor, UpgradeSkillNode) and keep all HUD elements inside ResponsiveCanvas/ModalShell with zero hardcoded player-facing strings.
After updating src/localization/WildHunter.csv, run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1`.
Then run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, update TASK-073.md (Status -> DONE + Completion Note) and Section 6 of docs/CURSOR_SOLO_PROTOCOL.md, and report changed files and test summary concisely.
```

## 7. Completion Note
- **Date**: `2026-12-15`
- **Model**: `Grok 4.7 High`
- **verify.ps1**: `PASS 548/548 (72 files)` (`541 -> 548`; `EquipmentUiRules.spec.luau` 4 cases, `DiabloFarmingBalance.spec.luau` 3 cases). `sync-content.ps1` exit 0. Localization `320 -> 357 keys`.
- Added pure `EquipmentUiRules` (`buildStageRows`, `formatContinuousSummary`, `sortAffixesForTooltip`, `classifySkillBranch`). `EquipmentAffixRules.getStagedStatSpec` does not exist and that module was out of scope, so missing stage rows take `maxLevel` from `resolveStageSummary(statKey, 0)`.
- Equipment HUD now parses affixes, lock, defense, staged stats, dismantle results, and a full bag. The gear tab shows the 11-stat summary, 14 equipped slots, bag `N / max`, filters, Lock / Dismantle / batch `Dismantle <= Rare` (`maxGradeId = 2`), and a select-to-inspect panel on the existing EquipmentAction remotes. The skill tab groups E / R / Utility and shows `Hunter Lv.X` when the hunter is below `unlockHunterLv`.
- `TempShield` HUD stays unbuilt: `CombatController` is out of scope for this ticket.
