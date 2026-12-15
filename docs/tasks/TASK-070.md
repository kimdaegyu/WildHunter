# TASK-070: Non-Overlapping SkillTree Overhaul (`E/R` Unlock, MoveDist/Range, Cooldown & Damage)

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: HackAndSlash / BossAction

## 1. Goal (1-2 sentences)
Overhaul `SkillTreeDataSheet` and `SkillTreeRules` to eliminate all stat overlap with the 11 equipment stats: unlock `Skill1 (E)` at Hunter Lv.2 and `Skill2 (R)` at Hunter Lv.4, specialize `E` (dash distance, cooldown, damage) and `R` (attack range, cooldown, damage) plus non-overlapping Hunter utility nodes (`DodgeCooldownReducePct`, `PartBreakPct`, `StunPct`, `MagicFindPct`), and wire unlock/scaling enforcement into combat FSM and server validation.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Table/SkillTreeDataSheet.xlsx` *(replace overlapping nodes with 12 non-overlapping `WeaponType = All` nodes + `UnlockHunterLv` column)*
- `src/localization/WildHunter.csv` *(sync new `SkillTree.*` EN + KO strings via `scripts/sync-content.ps1`)*
- `src/ReplicatedStorage/Shared/Rules/SkillTreeRules.luau`
- `src/ReplicatedStorage/Shared/Config/EquipmentTableLoader.luau` *(load `UnlockHunterLv` and new `StatType` values)*
- `src/ReplicatedStorage/Shared/Config/CombatTableLoader.luau` *(update `copyModifiers` / `configsByType[weaponType].modifiers` to carry all new `CombatModifiers` fields; default `skill1Unlocked = true`, `skill2Unlocked = true` when `modifiers == nil` so legacy test callers keep working)*
- `src/ServerScriptService/Server/Domain/EquipmentSessionDomain.luau` *(pass `hunterLevel` into `SkillTreeRules.canUpgrade` / `upgrade`)*
- `src/ReplicatedStorage/Shared/Rules/CombatActionFSM.luau` *(enforce `skill1Unlocked` / `skill2Unlocked`, apply `skill1CooldownMult`, `skill2CooldownMult`, `skill1MoveDistMult`)*
- `src/ServerScriptService/Server/Domain/CombatSessionDomain.luau` *(extend `CombatEquipmentStats` with optional `skill1Unlocked`, `skill2Unlocked`, `skill1DamageMult`, `skill2DamageMult`, `skill2RangeMult`; enforce `"SkillLocked"` and apply damage/range/partBreak/stun multipliers)*
- `src/ServerScriptService/Server/Adapters/EquipmentRuntimeAdapter.luau` & `CombatRuntimeAdapter.luau` *(forward updated `CombatModifiers` and replicate `Skill1Unlocked`, `Skill2Unlocked`, `Skill1MoveDistMult`, `Skill1CooldownMult`, `Skill2RangeMult`, `Skill2CooldownMult` Player attributes)*
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau` *(read replicated attributes, gate `E`/`R` inputs when locked, scale `Skill2` local hitbox reach by `skill2RangeMult`, show lock indicator + unlock Lv on `E`/`R` buttons)*
- `src/StarterPlayer/StarterPlayerScripts/Client/EquipmentHudController.client.luau` *(minimal compatibility update ONLY: update `SKILL_STAT_KEYS` to the 12 new `StatType` keys; do NOT redesign layout)*
- Update `tests/unit/SkillTreeRules.spec.luau`, `tests/unit/CombatActionFSM.spec.luau`, `tests/unit/CombatSessionDomain.spec.luau`, `tests/unit/EquipmentSessionDomain.spec.luau`, `tests/sim/CombatTimelines.spec.luau`.

### Out of Scope (Do NOT touch)
- `EquipmentAffixRules.luau` / `DataConfig.luau` (completed in `TASK-068..069`).
- Diablo field/boss gear drop loops (`TASK-071`).
- Runtime wiring of the 11 equipment stats (`TASK-072`).
- Full 14-slot Equipment HUD layout redesign (`TASK-073` — in `EquipmentHudController.client.luau` touch only `SKILL_STAT_KEYS` for the 12 new `StatType` keys).

## 3. Reference (Optional — KDS Reuse)
- Follows `docs/GDD.md` (§4.4) and `docs/DATA_SCHEMA.md` (§5).

## 4. Specification & Data Contracts

### 4.1 New `SkillTreeDataSheet.xlsx` Node Roster (12 Nodes, `WeaponType = All`)
| Id | NameKey | StatType | ValuePerRank | MaxRank | PrereqNodeId | UnlockHunterLv | CostType | BaseCost | CostGrowth |
|---|---|---|---|---|---|---|---|---|---|
| `1` | `SkillTree.Skill1Unlock.Name` | `Skill1Unlock` | `1` | `1` | `0` | `2` | `SkillPoint` | `1` | `1` |
| `2` | `SkillTree.Skill1MoveDist.Name` | `Skill1MoveDistPct` | `0.06` | `5` | `1` | `2` | `SkillPoint` | `1` | `1` |
| `3` | `SkillTree.Skill1Cooldown.Name` | `Skill1CooldownReducePct` | `0.06` | `5` | `1` | `3` | `SkillPoint` | `1` | `1` |
| `4` | `SkillTree.Skill1Damage.Name` | `Skill1DamagePct` | `0.10` | `5` | `1` | `3` | `SkillPoint` | `1` | `1` |
| `5` | `SkillTree.Skill2Unlock.Name` | `Skill2Unlock` | `1` | `1` | `0` | `4` | `SkillPoint` | `1` | `1` |
| `6` | `SkillTree.Skill2Range.Name` | `Skill2RangePct` | `0.05` | `5` | `5` | `4` | `SkillPoint` | `1` | `1` |
| `7` | `SkillTree.Skill2Cooldown.Name` | `Skill2CooldownReducePct` | `0.06` | `5` | `5` | `5` | `SkillPoint` | `1` | `1` |
| `8` | `SkillTree.Skill2Damage.Name` | `Skill2DamagePct` | `0.10` | `5` | `5` | `5` | `SkillPoint` | `1` | `1` |
| `9` | `SkillTree.NimbleRoll.Name` | `DodgeCooldownReducePct` | `0.06` | `5` | `0` | `1` | `SkillPoint` | `1` | `1` |
| `10` | `SkillTree.PartBreaker.Name` | `PartBreakPct` | `0.08` | `5` | `0` | `2` | `SkillPoint` | `1` | `1` |
| `11` | `SkillTree.HeavyImpact.Name` | `StunPct` | `0.08` | `5` | `0` | `3` | `SkillPoint` | `1` | `1` |
| `12` | `SkillTree.TreasureHunter.Name` | `MagicFindPct` | `0.10` | `5` | `0` | `1` | `SkillPoint` | `1` | `1` |

*Remove legacy overlapping StatTypes (`AttackSpeedPct`, `ChargeTimeReducePct`, `DamagePct`, `CriRateAdd`, `GaugeGainPct`) from the live sheet; keep `CombatModifiers` backward-compatible default fields (`attackSpeedMult = 1`, `chargeTimeMult = 1`, `damageMult = 1`, `criRateAdd = 0`, `gaugeGainMult = 1`) so existing combat callers never nil-error.*

### 4.2 `SkillTreeRules.luau` Contracts
```luau
export type StatType =
	"Skill1Unlock"
	| "Skill1MoveDistPct"
	| "Skill1CooldownReducePct"
	| "Skill1DamagePct"
	| "Skill2Unlock"
	| "Skill2RangePct"
	| "Skill2CooldownReducePct"
	| "Skill2DamagePct"
	| "DodgeCooldownReducePct"
	| "PartBreakPct"
	| "StunPct"
	| "MagicFindPct"

export type SkillNodeConfig = {
	id: number,
	weaponType: ScopeType,
	statType: StatType,
	valuePerRank: number,
	maxRank: number,
	prereqNodeId: number,
	unlockHunterLv: number?, -- default 1
	costType: "Gold" | "SkillPoint",
	baseCost: number,
	costGrowth: number,
}

export type SkillTreeState = {
	hunterLevel: number?, -- optional; default 1 when omitted
	skillPoints: number,
	gold: number,
	ranks: { [number]: number },
}

export type CombatModifiers = {
	-- Kept neutral (1 / 0) for backwards compatibility with existing callers:
	attackSpeedMult: number,
	chargeTimeMult: number,
	damageMult: number,
	criRateAdd: number,
	gaugeGainMult: number,
	-- Active SkillTree outputs:
	dodgeCooldownMult: number,   -- clamped >= 0.30
	skill1Unlocked: boolean,
	skill1MoveDistMult: number,  -- clamped [1.0, 1.35]
	skill1CooldownMult: number,  -- clamped [0.65, 1.0]
	skill1DamageMult: number,    -- 1 + sum (clamped [1.0, 2.0])
	skill2Unlocked: boolean,
	skill2RangeMult: number,     -- clamped [1.0, 1.30]
	skill2CooldownMult: number,  -- clamped [0.65, 1.0]
	skill2DamageMult: number,    -- 1 + sum (clamped [1.0, 2.0])
	partBreakMult: number,       -- 1 + sum
	stunMult: number,            -- 1 + sum
	magicFindBonus: number,      -- sum (0..0.50+)
}
```

### 4.3 Combat Enforcement & Scaling Rules
1. **Hunter Level Gate (`SkillTreeRules.canUpgrade`)**:
   - If `(state.hunterLevel or 1) < (node.unlockHunterLv or 1)`, return `false, "HunterLevelTooLow"`.
2. **`CombatActionFSM.luau`**:
   - If `config.modifiers.skill1Unlocked == false`, reject `"Skill1"` input (both from `Idle` and from cancel/buffer). *(Default `nil` treated as `true` so legacy unit tests that construct synthetic `modifiers` without `skill1Unlocked` keep working cleanly, while real `SkillTreeRules.computeModifiers` returns explicit `boolean`!)*
   - Same for `"Skill2"` and `skill2Unlocked == false`.
   - `Skill1` cooldown = `move.cooldownSec * finiteMult(config.modifiers.skill1CooldownMult, 1)`; `Skill2` cooldown = `move.cooldownSec * finiteMult(config.modifiers.skill2CooldownMult, 1)`.
   - `Skill1` forward lunge distance = `move.attackMoveDist * finiteMult(config.modifiers.skill1MoveDistMult, 1)` (existing Target Soft-Stop in `CombatController` automatically prevents overshooting bosses!).
3. **`CombatSessionDomain.luau`**:
   - Reject `moveSlot == "Skill1"` with `"SkillLocked"` when `equipmentStats.skill1Unlocked == false`; reject `moveSlot == "Skill2"` with `"SkillLocked"` when `equipmentStats.skill2Unlocked == false`.
   - Multiply `Skill1` motion damage by `equipmentStats.skill1DamageMult or 1`; multiply `Skill2` motion damage by `equipmentStats.skill2DamageMult or 1`.
   - Multiply `Skill2` authoritative server reach check (`hitboxRange`) by `equipmentStats.skill2RangeMult or 1`.
   - Combine SkillTree `partBreakMult` and `stunMult` multiplicatively with Armor Set `partBreakMult`/`stunMult`.
4. **Client HUD Lock Feedback (`CombatController.client.luau`)**:
   - Read `Skill1Unlocked`, `Skill2Unlocked`, `Skill1MoveDistMult`, `Skill1CooldownMult`, `Skill2RangeMult`, `Skill2CooldownMult` from `Player` attributes replicated by `EquipmentRuntimeAdapter` (defaulting unlocks to `true` if attribute is `nil` so non-profile Studio tests never soft-lock).
   - Dim and badge `E` (`Lv.2`) / `R` (`Lv.4`) HUD & Mobile Touch buttons while locked, and block local FSM dispatch.
5. **Localization (`WildHunter.csv`)**:
   - Add EN (`Source`) + KO (`ko`) entries for all 12 new `SkillTree.*.Name` keys and 12 `SkillStat.*` keys (`SkillStat.Skill1Unlock`, `SkillStat.Skill1MoveDistPct`, `SkillStat.Skill1CooldownReducePct`, `SkillStat.Skill1DamagePct`, `SkillStat.Skill2Unlock`, `SkillStat.Skill2RangePct`, `SkillStat.Skill2CooldownReducePct`, `SkillStat.Skill2DamagePct`, `SkillStat.DodgeCooldownReducePct`, `SkillStat.PartBreakPct`, `SkillStat.StunPct`, `SkillStat.MagicFindPct`) and remove obsolete `SkillTree.*` / `SkillStat.*` keys that are no longer referenced.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `SkillTreeRules.spec.luau` verifies `HunterLevelTooLow` gating for `Skill1Unlock` (Lv.2) and `Skill2Unlock` (Lv.4), prerequisite enforcement (`Skill1MoveDist` requires `Skill1Unlock`), cap clamps (`skill1CooldownMult >= 0.65`, `skill1MoveDistMult <= 1.35`, `skill2RangeMult <= 1.30`), and zero overlap with the 11 equipment stats.
- [x] `CombatActionFSM.spec.luau` verifies locked `Skill1`/`Skill2` cannot trigger or buffer, and unlocked skills apply `skill1CooldownMult`, `skill1MoveDistMult`, `skill2CooldownMult`.
- [x] `CombatSessionDomain.spec.luau` verifies server rejection of locked `Skill1`/`Skill2` (`"SkillLocked"`), `skill1DamageMult`/`skill2DamageMult`, and expanded `Skill2` range (`skill2RangeMult`).
- [x] `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1` and `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` both exit 0.
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 5.1 Completion Note (Cursor Solo, 2026-12-15)
- `sync-content.ps1` -> `320 keys`. `verify.ps1` -> `PASS 522/522 (69 files)`.
- `SkillTreeDataSheet` is 12 `WeaponType = All` nodes with `UnlockHunterLv`. Legacy combat multipliers stay at identity (`attackSpeedMult = 1`, `chargeTimeMult = 1`, `damageMult = 1`, `criRateAdd = 0`, `gaugeGainMult = 1`). Empty ranks lock `E`/`R`; nil modifiers still unlock them for legacy callers.
- Server hit checks reject `"SkillLocked"`, scale Skill1/Skill2 motion damage and Skill2 `hitboxRange`, and multiply SkillTree `partBreakMult`/`stunMult` with armor-set multipliers. Field cleave and lobby PVP Skill2 reach use the same range multiplier.
- Also updated `tests/unit/EquipmentTableLoader.spec.luau` so the loader assertions match the new 12-node sheet (required for `verify.ps1`).
- Not done by design: obsolete `skillRanks` refund (`DataConfig.luau` is out of scope; existing ranks on ids 1–12 now map to the new nodes), Diablo drop loops (`TASK-071`), equipment-stat runtime (`TASK-072`), 14-slot HUD redesign (`TASK-073`). The current skills tab only passes `hunterLevel` into `canUpgrade` so the existing upgrade button follows the new gate.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-070.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
After editing SkillTreeDataSheet.xlsx and WildHunter.csv, run `powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1`.
Then run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, and report changed files and test summary concisely.
```
