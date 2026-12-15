# TASK-068: Pure 11-Stat Hybrid Affix, Slot Identity & Stage Clamping Engine

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: HackAndSlash / BossAction / Idle

## 1. Goal (1-2 sentences)
Implement a 100% pure-Luau hybrid stat engine (`EquipmentAffixRules.luau`) defining the 14-slot Slot Identity matrix, 4 continuous + 7 staged stats, 5-grade Diablo affix rolling (including Legendary 3-line/+2pt and Mythic 4-line/+2pt+highest mult), and stage-level clamping with excess-point tracking and MAX-level perks.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/EquipmentAffixRules.luau` *(new)*
- `tests/unit/EquipmentAffixRules.spec.luau` *(new)*

### Out of Scope (Do NOT touch)
- `DataConfig.luau`, `EquipmentStatsRules.luau`, `CraftingRules.luau`, `AccessoryDropRules.luau`, `EquipmentSessionDomain.luau` (integrated in `TASK-069`).
- `SkillTreeRules.luau`, `CombatActionFSM.luau`, `CombatSessionDomain.luau` (covered in `TASK-070` / `TASK-072`).
- Any Excel `.xlsx`/`.txt` files or Roblox Adapters/Client UI scripts.

## 3. Reference (Optional — KDS Reuse)
- Follows WildHunter's pure-Luau rule conventions (`BigNumberRules`, `WeightedRollRules`) and SSOT tables in `docs/GDD.md` (§4.1, §5.0) and `docs/DATA_SCHEMA.md`.

## 4. Specification & Data Contracts

### 4.1 Exported Types (`EquipmentAffixRules.luau`)
```luau
export type ContinuousStatKey = "AttackPower" | "CritRate" | "MaxHP" | "Defense"
export type StagedStatKey =
	"Focus"
	| "MoveSpeed"
	| "EvadeDistance"
	| "EnergyGain"
	| "SkillHealBonus"
	| "EnclosureGoldRate"
	| "DummyMasteryRate"
export type EquipmentStatKey = ContinuousStatKey | StagedStatKey

export type GearSlot14 =
	"Weapon"
	| "Head"
	| "Shoulder"
	| "Torso"
	| "Bracers"
	| "Hands"
	| "Belt"
	| "Legs"
	| "Feet"
	| "Necklace"
	| "Earring"
	| "RingL"
	| "RingR"
	| "Charm"

export type RollSlotKey =
	"Weapon"
	| "Head"
	| "Shoulder"
	| "Torso"
	| "Bracers"
	| "Hands"
	| "Belt"
	| "Legs"
	| "Feet"
	| "Necklace"
	| "Earring"
	| "Ring"
	| "Charm"

export type AffixEntry = {
	statKey: EquipmentStatKey,
	value: number, -- integer flat for AttackPower/MaxHP/Defense, float (0..1) for CritRate, integer points (1..2) for Staged
	isFixed: boolean?,
}

export type StageSummary = {
	statKey: StagedStatKey,
	totalPoints: number,
	maxLevel: number,
	effectiveLevel: number, -- math.min(totalPoints, maxLevel)
	excessPoints: number,   -- math.max(0, totalPoints - maxLevel)
	maxPerkActive: boolean, -- effectiveLevel >= maxLevel
	effectValue: number,    -- primary stage value at effectiveLevel (0 if Lv.0)
}

export type ContinuousRollRange = {
	min: number,
	max: number,
}

export type GradeAffixProfile = {
	gradeId: number,
	randomAffixCount: number,
	combatStagedPoints: number,     -- 0 for Common (not eligible), 1 for Rare/Epic, 2 for Legendary/Mythic
	productionStagedPoints: number, -- 1 for Common/Rare/Epic, 2 for Legendary/Mythic
	continuousGradeMult: number,    -- 1.0, 1.35, 1.85, 2.75, 4.5 (overridable via gradeStatMultById)
}

export type RollAffixesInput = {
	slot: RollSlotKey,
	gradeId: number,
	tier: number,                       -- positive int >= 1; scales continuous base ranges
	gradeStatMultById: { [number]: number }?,
	fixedBaseOverrides: { [ContinuousStatKey]: number }?, -- optional template base stats (e.g. Weapon.BaseDamage)
}

export type DefenseConfig = {
	constantK: number?, -- default 250
}

export type AggregatedHybridStats = {
	attackPower: number,
	critRate: number,       -- clamped [0, critRateCap] after adding baseCritRate (default 0.05, cap 0.80)
	maxHP: number,
	defense: number,
	defenseDmgMult: number, -- K / (K + defense)
	stages: { [StagedStatKey]: StageSummary },
}
```

### 4.2 Exact 14-Slot Identity Matrix (`SLOT_IDENTITY`)
Every `RollSlotKey` MUST enforce these exact fixed & random pools (no pool pollution):

| RollSlotKey | Fixed Stats (`fixed`) | Random Pool (`random`) |
|---|---|---|
| `Weapon` | `AttackPower` | `CritRate`, `Focus`, `EnergyGain` |
| `Head` | `Defense` | `CritRate`, `Focus`, `MaxHP` |
| `Shoulder` | `Defense` | `AttackPower`, `Focus`, `MaxHP` |
| `Torso` | `MaxHP`, `Defense` | `SkillHealBonus` |
| `Bracers` | *(none)* | `MaxHP`, `Defense`, `EvadeDistance`, `EnergyGain`, `DummyMasteryRate` |
| `Hands` | `AttackPower` | `CritRate`, `Focus`, `MaxHP`, `Defense` |
| `Belt` | *(none)* | `MaxHP`, `Defense`, `EnergyGain`, `SkillHealBonus` |
| `Legs` | `MaxHP`, `Defense` | `MoveSpeed`, `EvadeDistance` |
| `Feet` | `MoveSpeed` | `MaxHP`, `Defense`, `EvadeDistance` |
| `Necklace` | *(none)* | `AttackPower`, `CritRate`, `MaxHP`, `EnergyGain`, `SkillHealBonus`, `EnclosureGoldRate`, `DummyMasteryRate` |
| `Earring` | *(none)* | `EnergyGain`, `SkillHealBonus`, `EnclosureGoldRate`, `DummyMasteryRate` |
| `Ring` | *(none)* | `AttackPower`, `CritRate`, `MoveSpeed`, `EnclosureGoldRate` |
| `Charm` | *(none)* | `Focus`, `MoveSpeed`, `EvadeDistance`, `EnclosureGoldRate`, `DummyMasteryRate` |

*Note*: `Feet` has `MoveSpeed` as its fixed stat — its fixed value uses the grade's staged point value (`1` for Common/Rare/Epic on `Feet` fixed so Common Boots still grant `+1 MoveSpeed`, and `2` for Legendary/Mythic).

### 4.3 5-Grade Affix Profiles & Overflow Rule
1. **Grade Profiles**:
   - `1` (Common): `randomAffixCount = 1`, `combatStagedPoints = 0` (combat staged stats filtered out of random pool on Common; production staged stats allowed at `+1`), `productionStagedPoints = 1`, default `continuousGradeMult = 1.0`.
   - `2` (Rare): `randomAffixCount = 1`, `combatStagedPoints = 1`, `productionStagedPoints = 1`, default `continuousGradeMult = 1.35`.
   - `3` (Epic): `randomAffixCount = 2`, `combatStagedPoints = 1`, `productionStagedPoints = 1`, default `continuousGradeMult = 1.85`.
   - `4` (Legendary): `randomAffixCount = 3`, `combatStagedPoints = 2`, `productionStagedPoints = 2`, default `continuousGradeMult = 2.75`.
   - `5` (Mythic): `randomAffixCount = 4`, `combatStagedPoints = 2`, `productionStagedPoints = 2`, default `continuousGradeMult = 4.5`.
2. **Tier Scaling Formula for Continuous Stats** (`tier >= 1`, clamped finite integer):
   - `tierScale(tier) = 1.5 ^ (tier - 1)` (e.g., Tier 1 = `1.0x`, Tier 2 = `1.5x`, Tier 3 = `2.25x`).
   - Base Tier-1 roll ranges (multiplied by `tierScale(tier) * continuousGradeMult`, rounded to integer `>= 1` for flat stats):
     - `AttackPower`: Weapon fixed `25..32` (or `fixedBaseOverrides.AttackPower * (0.9..1.1)`), Armor/Acc flat `8..16`.
     - `MaxHP`: Fixed `75..120` (or `fixedBaseOverrides.MaxHP * (0.9..1.1)`), Random `45..80`.
     - `Defense`: Fixed `20..35` (or `fixedBaseOverrides.Defense * (0.9..1.1)`), Random `12..24`.
     - `CritRate`: `0.02..0.05` multiplied by `1 + 0.25 * (gradeId - 1)` (does NOT scale exponentially with tier; clamped to `[0.01, 0.25]` per single item, rounded to 4 decimals).
3. **Slot Pool Overflow Rule (Critical for Torso/Legs/Weapon/Earring/Ring at Legendary/Mythic)**:
   - First emit all `fixed` stats (`isFixed = true`).
   - Filter `random` pool for `gradeId` (for `gradeId == 1`, exclude combat staged stats `Focus/MoveSpeed/EvadeDistance/EnergyGain/SkillHealBonus` if at least 1 other stat exists in the slot's random pool; if a slot's random pool has ONLY combat staged stats, allow `+1` fallback so it never errors).
   - Draw `min(targetRandomCount, #eligiblePool)` distinct stats using injected `rng: () -> number` (Fisher-Yates or weighted swap without replacement).
   - If `remaining = targetRandomCount - drawnCount > 0` (e.g., Mythic `Torso` needs 4 random lines, has only 1 random stat `SkillHealBonus`, so `remaining = 3`):
     - For each remaining roll, add a **`+30%` overflow bonus** to the slot's primary fixed continuous stat (cycling across fixed continuous stats in order, e.g., `Torso` cycles `MaxHP -> Defense -> MaxHP`; if a slot has no fixed continuous stat, e.g., `Earring` on Mythic with 4 random stats, `#eligiblePool == 4` so `remaining == 0`).
     - This guarantees deterministic, duplicate-free, bounded affix arrays (`<= 6` entries per item) while rewarding Mythic rolls on every slot.

### 4.4 Stage Level Lookup Table (`STAGE_SPECS`)
- `Focus` (`maxLevel = 3`): `{ 0.10, 0.20, 0.30 }` (charge reduction; DualBlades gauge gain helper `getFocusDualBladesGaugeBonus(effectiveLevel)` returns `{ 0.15, 0.30, 0.45 }`, MAX perk `fullChargeDamageBonus = 0.10`).
- `MoveSpeed` (`maxLevel = 3`): `{ 0.06, 0.12, 0.18 }` (MAX perk `nonCombatBonus = 0.10`).
- `EvadeDistance` (`maxLevel = 3`): `{ 0.15, 0.30, 0.45 }` (MAX perk `postRollSpeedBonus = 0.15`, `durationSec = 1.5`).
- `EnergyGain` (`maxLevel = 3`): `{ 0.15, 0.30, 0.45 }` (MAX perk `combatPassivePerSec = 2`).
- `SkillHealBonus` (`maxLevel = 3`): `{ 0.20, 0.40, 0.60 }` (MAX perk `specialSuperArmor = true`, `overhealShieldRatio = 0.50`).
- `EnclosureGoldRate` (`maxLevel = 5`): `{ 0.10, 0.20, 0.30, 0.40, 0.50 }` (MAX perk `offlineCapBonus = 0.25`).
- `DummyMasteryRate` (`maxLevel = 5`): `{ 0.10, 0.20, 0.30, 0.40, 0.50 }` (MAX perk `freeDummySpecial = true`).

### 4.5 Exported Functions
- `EquipmentAffixRules.isValidStatKey(statKey: string): boolean`
- `EquipmentAffixRules.isStagedStat(statKey: string): boolean`
- `EquipmentAffixRules.isContinuousStat(statKey: string): boolean`
- `EquipmentAffixRules.getSlotIdentity(slot: RollSlotKey): { fixed: { EquipmentStatKey }, random: { EquipmentStatKey } }?`
- `EquipmentAffixRules.getGradeProfile(gradeId: number): GradeAffixProfile`
- `EquipmentAffixRules.rollAffixes(input: RollAffixesInput, rng: () -> number): { AffixEntry }`
- `EquipmentAffixRules.computeDefenseMultiplier(defense: number, constantK: number?): number`
  - Formula: `K / (K + math.max(0, defense))` where `K = (constantK and constantK > 0) or 250`. NaN/Inf defense treated as `0` (returns `1.0`).
- `EquipmentAffixRules.resolveStageSummary(statKey: StagedStatKey, rawPoints: number): StageSummary`
- `EquipmentAffixRules.getFocusDualBladesGaugeBonus(effectiveLevel: number): number`
- `EquipmentAffixRules.aggregateAffixes(affixLists: { { AffixEntry } }, baseAttack: number, baseHP: number, options: { baseCritRate: number?, critRateCap: number?, defenseConstantK: number? }?): AggregatedHybridStats`

### 4.6 Edge Cases
1. Invalid/NaN/Inf/negative values in `affixLists`, `rng()`, `tier`, `gradeId`, `defense` MUST clamp safely and never produce `NaN` or `math.huge`.
2. `CritRate` starts at `baseCritRate = 0.05` and hard-clamps to `critRateCap = 0.80` even if 6 slots roll high crit.
3. Staged points exceeding `maxLevel` MUST report accurate `totalPoints`, clamped `effectiveLevel = maxLevel`, `excessPoints = totalPoints - maxLevel`, and `maxPerkActive = true`.
4. `rollAffixes` MUST be deterministic for a fixed `rng` sequence and MUST NOT mutate caller tables.
5. `RingL` / `RingR` normalize to `"Ring"` if passed to `getSlotIdentity` or `rollAffixes` (or reject unknown slots cleanly).

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] `tests/unit/EquipmentAffixRules.spec.luau` covers:
  1. All 13 `RollSlotKey` Slot Identity pools (no forbidden stats ever rolled).
  2. Common(1) excludes combat staged stats on mixed pools; Rare(2)/Epic(3) grant `+1` staged pts; Legendary(4) rolls 3 random affixes with `+2` staged pts; Mythic(5) rolls 4 random affixes with `+2` staged pts and `4.5x` continuous scaling.
  3. Overflow handling on narrow-pool slots (`Torso`, `Legs`, `Weapon`, `Head`) at Legendary & Mythic (no duplicates, no crash, boosted fixed continuous stat).
  4. Stage clamping (`0`, `1..maxLevel`, `maxLevel + 2` -> `excessPoints = 2`, `maxPerkActive = true`) for all 7 staged stats including `Focus` DualBlades helper.
  5. `CritRate` 5% base + 80% cap, `Defense` diminishing returns (`defense = 0 -> 1.0`, `defense = 250 -> 0.5`, negative/NaN -> `1.0`).
  6. Determinism and immutability checks.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content check + all Lune tests).
- [ ] Zero Roblox engine globals inside `EquipmentAffixRules.luau`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-068.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 7. Implementation Result
- Added pure `EquipmentAffixRules`: 13-slot identity, grade profiles (`1.0 / 1.35 / 1.85 / 2.75 / 4.5`), tier `1.5^(tier-1)` continuous rolls, Common combat-staged filter with Torso/Legs `+1` fallback, and Feet fixed `MoveSpeed` at `+1` on Common–Epic / `+2` on Legendary–Mythic.
- Narrow pools (`Torso`, `Legs`, `Weapon`, `Head`) keep distinct random lines and stack each leftover roll as `+30%` of the original fixed continuous line, cycling `MaxHP -> Defense` on two-stat slots. `RingL` / `RingR` normalize to `Ring`.
- `resolveStageSummary` clamps all 7 staged stats and reports excess points. Crit aggregates from `0.05` to a `0.80` cap. Defense uses `K / (K + Defense)` with `K = 250`.
- `verify.ps1`: `PASS 501/501 (68 files)`.
