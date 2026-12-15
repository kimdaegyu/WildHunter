# TASK-073: 14-Slot Equipment HUD, Stage Clamping (`+N 초과`) UI & Diablo Balance Simulation

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: TODO
- **Pillar**: HackAndSlash / BossAction / Idle

## 1. Goal (1-2 sentences)
Upgrade `EquipmentHudController` to display the 14-slot Diablo gear loadout (`Weapon` + 8 Armor + 5 Accessories incl. `Charm`), item affix tooltips, a unified 11-stat summary panel highlighting staged levels (`Lv.X/MAX`, active MAX perks, and red `"+N 초과"` excess-point warnings), and the revamped `E`/`R` unlock SkillTree tab — backed by a deterministic Lune balance simulation (`tests/sim/DiabloFarmingBalance.spec.luau`).

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/EquipmentUiRules.luau` *(new pure UI formatting helper: stat rows, stage clamping badge status `"Normal" | "Max" | "Excess"`, excess string formatting, item affix line sorting)*
- `tests/unit/EquipmentUiRules.spec.luau` *(new)*
- `tests/sim/DiabloFarmingBalance.spec.luau` *(new deterministic Lune sim validating 14-slot farming curves, EHP/Defense+Lifesteal boss survival, and Pen gold/mastery inflation bounds)*
- `src/StarterPlayer/StarterPlayerScripts/Client/EquipmentHudController.client.luau` *(14-slot loadout grid, affix detail inspector, 4 Continuous + 7 Staged summary with `"+N 초과"` warning & MAX perk indicator, updated SkillTree tab with `UnlockHunterLv` & `E/R` branches, inventory cap `N / 200` counter)*
- `src/localization/WildHunter.csv` *(sync any new HUD labels EN + KO via `scripts/sync-content.ps1`)*

### Out of Scope (Do NOT touch)
- `DataConfig.luau`, `EquipmentAffixRules.luau`, `EquipmentDropRules.luau`, `SkillTreeRules.luau`, or Server Adapters (`TASK-068..072`).
- Combat HUD touch button layout in bottom-right (`Y >= 0.66` reserved per `docs/UI_GUIDELINES.md`).

## 3. Reference (Optional — KDS Reuse)
- Follow `docs/UI_GUIDELINES.md` and skill `responsive-roblox-ui` (`ReplicatedStorage.Core.ResponsiveCanvas`, virtual `1920x1080`, zero hardcoded UI strings — always use `Localization` + `LocalizationKeys`).

## 4. Specification & Data Contracts

### 4.1 Pure UI Formatter (`EquipmentUiRules.luau`)
```luau
export type StageBadgeStatus = "Inactive" | "Growing" | "Max" | "Excess"

export type StageDisplayRow = {
	statKey: EquipmentAffixRules.StagedStatKey,
	effectiveLevel: number,
	maxLevel: number,
	totalPoints: number,
	excessPoints: number,
	status: StageBadgeStatus, -- Inactive (0), Growing (1..max-1), Max (==max), Excess (>max)
	maxPerkActive: boolean,
}
```
- `EquipmentUiRules.buildStageRows(stages)` returns all 7 staged stats in canonical order (`Focus`, `MoveSpeed`, `EvadeDistance`, `EnergyGain`, `SkillHealBonus`, `EnclosureGoldRate`, `DummyMasteryRate`) with deterministic `status`.
- `EquipmentUiRules.formatContinuousSummary(totalStats)` formats `AttackPower` (BigNumber-safe), `CritRate` (`5.0%..80.0%` + cap badge if `>= 0.80`), `MaxHP`, and `Defense` (`Defense (XX.X% DR)`).
- `EquipmentUiRules.sortAffixesForTooltip(affixes)` places fixed stats first, then continuous stats, then staged stats.

### 4.2 `EquipmentHudController.client.luau` Updates
1. **14-Slot Loadout Grid**:
   - Weapon (`1`), Armor (`Head`, `Shoulder`, `Torso`, `Bracers`, `Hands`, `Belt`, `Legs`, `Feet`), Accessories (`Necklace`, `Earring`, `RingL`, `RingR`, `Charm`).
   - Show 5-Grade border color (`GradeDataSheet.ColorHex`), Lock icon, and active 2/4 Armor Set count badges.
2. **Item Detail & Affix List**:
   - Displays Fixed stats (`[고정]` / `[Fixed]`) in emerald/white, Random Continuous stats in sky-blue, Staged skill points (`+1` / `+2`) in gold/violet.
   - Displays Equipment Inventory capacity counter (`current / 200`) alongside existing single & batch-by-grade Dismantle buttons.
3. **11-Stat Summary Panel**:
   - Top block: 4 Continuous stats (`AttackPower`, `CritRate` with `80% MAX` tag, `MaxHP`, `Defense` with `%` damage reduction).
   - Bottom block: 7 Staged stats with segmented level pips (`■ ■ □`), emerald `MAX` perk badge when `effectiveLevel == maxLevel`, and **crimson `"+N 초과"` (`"+N Excess"`)** warning label when `excessPoints > 0` (matching the Excel simulator).
4. **SkillTree Tab**:
   - Group nodes clearly into `Skill1 (E)`, `Skill2 (R)`, and `Hunter Utility` sections; show required `Hunter Lv.X` lock state and current rank (`rank / maxRank`).
5. **Responsive Safety**:
   - Mount strictly inside `ResponsiveCanvas`, use `UIListLayout` / `UIGridLayout` + `ScrollingFrame` for mobile phone/tablet/PC windowed readability, zero pixel-only 3D billboards, and zero hardcoded strings.

### 4.3 Deterministic Balance Simulation (`tests/sim/DiabloFarmingBalance.spec.luau`)
Simulate and assert healthy game-economy & combat curves (seeded RNG, 100% deterministic):
1. **Diablo Loot Curve (500 Field Mob Kills + 30 Boss Kills)**:
   - Verifies all 14 slots drop with expected frequency, MagicFind `+50%` visibly improves Legendary/Mythic drop share without flooding Mythics (>15% cap on field), and Target Crafting consumes dismantled mats cleanly.
2. **Boss EHP & Lifesteal Survival Check**:
   - Compares Tier-1 starter gear vs Tier-3 Legendary (`Defense` + `MaxHP` + `SkillHealBonus` Lv.3) against boss heavy hits: verifies `Defense` mitigation stays strictly bounded (`<= 75% DR`, never invincible) and `Special (Q)` lifesteal + overheal shield provides strong sustain without infinite immortality.
3. **Idle Economy Bound**:
   - Verifies `EnclosureGoldRate` Lv.5 (`+50%` GPS, `15h` offline cap) and `DummyMasteryRate` Lv.5 (`+50%` mastery) stay strictly bounded and finite even when 14 slots stack excessive production points (clamping prevents inflation).

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `EquipmentUiRules.spec.luau` verifies all 4 `StageBadgeStatus` states, canonical 7-row order, `Defense` DR percentage formatting, `CritRate` 80% cap badge, and tooltip affix sorting.
- [ ] `tests/sim/DiabloFarmingBalance.spec.luau` passes all 3 balance assertions deterministically.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` and `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exit 0 (including localization audit).
- [ ] Zero Roblox engine globals inside `Shared/Rules/` or `tests/sim/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-073.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
If WildHunter.csv is updated, run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1`.
Then run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, and report changed files and test summary concisely.
```
