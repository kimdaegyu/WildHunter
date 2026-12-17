# TASK-109: Skill Tree v2 Overhaul (Lv 1–99 Derived SP, 13-Node Auto-Unlock, Option B Stats & Lobby-Only Apply/Reset)

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: HackAndSlash

## 1. Goal (1-2 sentences)
Upgrade the Skill Tree pure rules, table loader, unified stat calculator (Option B `(Base + Gear) * (1 + Skill%)`), and server session/adapter to support the new 5-hub 13-node Lv 1–99 skill tree: auto-unlocking `Skill 1` at Hunter Lv 5 and `Skill 2` at Hunter Lv 10, deriving remaining Skill Points safely on load/migration (refunding removed `Skill1Unlock`/`Skill2Unlock`/`MagicFindPct` nodes), and adding Lobby-only `ApplySkillTree` + free `ResetSkillTree` remote actions.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/HunterLevelRules.luau` *(add `getTotalEarnedSkillPoints` helper)*
- `src/ReplicatedStorage/Shared/Rules/SkillTreeRules.luau` *(add `SKILL1_UNLOCK_LEVEL = 5`, `SKILL2_UNLOCK_LEVEL = 10`, `BaseDamagePct`, `BaseHPPct`, `hpMult`/`baseDamagePct`/`baseHpPct` in `CombatModifiers`, `reconcileRanks`, `applySnapshot`, `resetRanks`; pass optional `hunterLevel` into `computeModifiers`)*
- `src/ReplicatedStorage/Shared/Rules/EquipmentStatsRules.luau` *(add additive `skillDamagePctAdd` / `skillHpPctAdd` and `skillHpMult` support in `computeTotalStats` for Option B `(Base + Gear) * (1 + SetPct + SkillPct)`)*
- `src/ReplicatedStorage/Shared/Rules/EquipmentUiRules.luau` *(add `"Core"` or map `BaseDamagePct`/`BaseHPPct` cleanly in `classifySkillBranch`)*
- `src/ReplicatedStorage/Shared/Config/EquipmentTableLoader.luau` *(accept `BaseDamagePct` / `BaseHPPct` in `SKILL_STATS`, parse new optional/required layout columns `Tier`, `NodeShape`, `PosX`, `PosY`, `IconId` into `SkillNodeCatalogEntry`)*
- `src/ServerScriptService/Server/Core/DataConfig.luau` *(set `default.skillPoints = 1` so new Lv 1 hunters start with 1 SP matching `HunterLevelDataSheet` Row 1)*
- `src/ServerScriptService/Server/Domain/EquipmentSessionDomain.luau` *(add `reconcileSkillState`, `applySkillTree`, `resetSkillTree`; pass `profile.hunterLevel` into `SkillTreeRules.computeModifiers`; forward `baseDamagePct` / `baseHpPct` to `EquipmentStatsRules.computeTotalStats`; derive `skillPoints` consistently in `buildSnapshot`)*
- `src/ServerScriptService/Server/Adapters/EquipmentRuntimeAdapter.luau` *(add `ApplySkillTree` & `ResetSkillTree` RemoteEvent handlers + `RequestGate` limits; enforce Lobby-only via lazy `DungeonRuntimeAdapter.getPlayerFloor(player.UserId) ~= nil` -> `"InDungeon"`; reconcile legacy profiles on `sessionReady`; return `0` in `playerMagicFind`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau` *(update `Hud.lockLevel` to `SkillTreeRules.SKILL1_UNLOCK_LEVEL` = `5` and `SkillTreeRules.SKILL2_UNLOCK_LEVEL` = `10`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/EquipmentHudController.client.luau` *(minimal compile-safe update only: add `BaseDamagePct` and `BaseHPPct` entries to `SKILL_STAT_KEYS` so legacy tab renders cleanly until `TASK-110` replaces the Skills view)*
- Unit & simulation tests:
  - `tests/unit/HunterLevelRules.spec.luau`
  - `tests/unit/SkillTreeRules.spec.luau`
  - `tests/unit/EquipmentStatsRules.spec.luau`
  - `tests/unit/EquipmentTableLoader.spec.luau`
  - `tests/unit/EquipmentSessionDomain.spec.luau`
  - `tests/unit/EquipmentUiRules.spec.luau`
  - `tests/unit/DataConfig.spec.luau`
  - `tests/sim/CombatTimelines.spec.luau`
  - `tests/sim/EquipmentBuilds.spec.luau`
  - `tests/sim/IdleProgression.spec.luau`

### Out of Scope (Do NOT touch)
- Excel `.xlsx`/`.txt` tables, `src/localization/WildHunter.csv`, `WildHunter.rojo.csv`, and `LocalizationKeys.luau` — ALREADY updated and synced by Antigravity (`SkillTreeDataSheet.txt` has 13 rows, `HunterLevelDataSheet.txt` has 99 rows).
- Official Diablo-style fixed-board Skills GUI (`SkillTreeView.luau`, `SkillTreeUiRules.luau`, Draft popups, mobile overlay) — deferred strictly to `TASK-110`.
- `EquipmentDropRules.luau` / `CombatTableLoader.luau` drop or moveset formulas (keep `magicFindBonus = 0` on `CombatModifiers` for clean compatibility).

## 3. Reference
- Updated sheets & schema SSOT: `docs/DATA_SCHEMA.md` (§5, §15), `src/ReplicatedStorage/Shared/Table/SkillTreeDataSheet.txt`, `src/ReplicatedStorage/Shared/Table/HunterLevelDataSheet.txt`.
- Lazy `DungeonRuntimeAdapter` pattern (avoids circular require): `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau` (`dungeonAdapter().getPlayerFloor(userId)`).

## 4. Specification & Data Contracts

### 4.1 `HunterLevelRules.luau` — Derived Total Skill Points (Lv 1..99)
Add:
```luau
function HunterLevelRules.getTotalEarnedSkillPoints(
	hunterLevel: number,
	levelsById: { [number]: HunterLevelConfig }
): number
```
- Sums `levelsById[lv].skillPointsReward` for `lv = 1` up to `math.floor(hunterLevel)` (clamping `hunterLevel < 1` to `1`, stopping cleanly if a level row is missing or non-finite).
- For the new `HunterLevelDataSheet.txt` (`1..99`, `SkillPointsReward = 1` on every row): Lv 1 returns `1`, Lv 5 returns `5`, Lv 99 returns `99`.

### 4.2 `SkillTreeRules.luau` — Constants, Types, Auto-Unlock & Snapshot Validation
- Export constants:
  ```luau
  SkillTreeRules.SKILL1_UNLOCK_LEVEL = 5
  SkillTreeRules.SKILL2_UNLOCK_LEVEL = 10
  ```
- Extend `StatType` & `STAT_TYPES` with `"BaseDamagePct"` and `"BaseHPPct"`.
  - Keep `"Skill1Unlock"`, `"Skill2Unlock"`, `"MagicFindPct"` in the type/default `sums` ONLY if needed for backward-compatible unit tests, OR cleanly support `"BaseDamagePct" | "BaseHPPct" | "Skill1MoveDistPct" | "Skill1CooldownReducePct" | "Skill1DamagePct" | "Skill2RangePct" | "Skill2CooldownReducePct" | "Skill2DamagePct" | "DodgeCooldownReducePct" | "PartBreakPct" | "StunPct"` while keeping `magicFindBonus = 0` on `CombatModifiers`.
- Extend `SkillNodeConfig` with optional layout fields (populated by `EquipmentTableLoader`):
  ```luau
  export type NodeShape = "Circle" | "Square" | "Diamond"
  -- Add to SkillNodeConfig:
  tier: number?,
  nodeShape: NodeShape?,
  posX: number?,
  posY: number?,
  iconId: number?,
  ```
- Extend `CombatModifiers`:
  ```luau
  -- Existing fields preserved, plus:
  hpMult: number,          -- 1 + sums.BaseHPPct
  baseDamagePct: number,   -- sums.BaseDamagePct (e.g., 0.35 at max BaseDamage1 + BaseDamage2)
  baseHpPct: number,       -- sums.BaseHPPct (e.g., 0.35 at max BaseHP1 + BaseHP2)
  -- And damageMult = 1 + sums.BaseDamagePct (previously hardcoded to 1)
  ```
- Update `SkillTreeRules.computeModifiers(ranks, nodes, weaponType, hunterLevel: number?)`:
  - `skill1Unlocked`: when `hunterLevel` is a finite number, `hunterLevel >= SkillTreeRules.SKILL1_UNLOCK_LEVEL` (`5`). When `hunterLevel == nil`, fallback to checking legacy `Skill1Unlock` node rank >= 1 (default `false`).
  - `skill2Unlocked`: when `hunterLevel` is a finite number, `hunterLevel >= SkillTreeRules.SKILL2_UNLOCK_LEVEL` (`10`). When `hunterLevel == nil`, fallback to checking legacy `Skill2Unlock` node rank >= 1 (default `false`).
  - `damageMult = clampFinite(1 + sums.BaseDamagePct, 1, 5, 1)`
  - `hpMult = clampFinite(1 + sums.BaseHPPct, 1, 5, 1)`
  - Keep existing safe clamps: `skill1MoveDistMult [1, 1.35]`, `skill1CooldownMult [0.65, 1]`, `skill1DamageMult [1, 2]`, `skill2RangeMult [1, 1.30]`, `skill2CooldownMult [0.65, 1]`, `skill2DamageMult [1, 2]`, `dodgeCooldownMult >= 0.30`.
- Add pure snapshot validation, reconciliation, and reset functions:
  ```luau
  export type ReconciledSkillTree = {
      ranks: { [number]: number },
      spentPoints: number,
      remainingPoints: number,
      changed: boolean,
  }

  function SkillTreeRules.reconcileRanks(
      rawRanks: { [number]: number },
      nodes: { [number]: SkillNodeConfig },
      hunterLevel: number,
      totalEarnedPoints: number
  ): ReconciledSkillTree

  function SkillTreeRules.applySnapshot(
      hunterLevel: number,
      totalEarnedPoints: number,
      nodes: { [number]: SkillNodeConfig },
      proposedRanks: { [number]: number }
  ): (boolean, ReconciledSkillTree | string)

  function SkillTreeRules.resetRanks(
      totalEarnedPoints: number
  ): ReconciledSkillTree
  ```
- **Exact Validation Rules (`applySnapshot` — $O(N)$)**:
  1. Reject non-table `proposedRanks` (`"InvalidPayload"`).
  2. For every `(nodeId, rank)` in `proposedRanks`:
     - Verify `node = nodes[nodeId]` exists (`"UnknownNode"`).
     - Verify `rank` is a finite integer `>= 0` (`"InvalidRank"`).
     - If `rank == 0`, omit from resulting `ranks`.
     - If `rank > 0`: verify `rank <= node.maxRank` (`"MaxRank"`), `hunterLevel >= requiredHunterLevel(node)` (`"HunterLevelTooLow"`), and if `node.prereqNodeId > 0` verify `(proposedRanks[node.prereqNodeId] or 0) >= 1` (`"MissingPrerequisite"`).
     - Compute `SkillPoint` cost as sum of `getUpgradeCost(node, r)` for `r = 0 .. rank - 1` (for `baseCost=1, costGrowth=1`, equals `rank`).
  3. Verify `totalCost <= math.max(0, math.floor(totalEarnedPoints))` (`"InsufficientSkillPoints"`).
  4. Return `true, { ranks = cleanRanks, spentPoints = totalCost, remainingPoints = totalEarned - totalCost, changed = true }`.
- **Exact Reconciliation Rules (`reconcileRanks`)**:
  1. Iterates `rawRanks` in deterministic sorted `nodeId` order; skips unknown IDs (e.g., deleted `1, 5, 12`), non-positive/non-finite ranks, or nodes where `hunterLevel < requiredHunterLevel(node)` (marks `changed = true`).
  2. Clamps rank to `1..node.maxRank` (marks `changed = true` if reduced).
  3. If cumulative spent cost exceeds `totalEarnedPoints`, trims excess ranks deterministically (descending `nodeId`) until `spent <= totalEarnedPoints` (marks `changed = true`).
  4. Returns `remainingPoints = math.max(0, totalEarnedPoints - spent)`.

### 4.3 `EquipmentStatsRules.luau` — Option B Additive `%` Pipeline
- Extend `TotalStatsInput`:
  ```luau
  skillHpMult: number?,
  skillDamagePctAdd: number?,
  skillHpPctAdd: number?,
  ```
- In `EquipmentStatsRules.computeTotalStats`:
  - **Damage**:
    - If `isFiniteNumber(input.skillDamagePctAdd)`:
      `damage = BigNumberRules.mul(aggregated.attackPower, math.max(0, 1 + bonuses.damagePct + (input.skillDamagePctAdd :: number)))`
    - Else (backward compatibility for existing callers passing `skillDamageMult`):
      `damage = BigNumberRules.mul(BigNumberRules.mul(aggregated.attackPower, 1 + bonuses.damagePct), optionalMultiplier(input.skillDamageMult))`
    - Then multiply by `masteryMult` as before.
  - **HP**:
    - If `isFiniteNumber(input.skillHpPctAdd)`:
      `hpScale = aggregated.maxHP * math.max(0, 1 + bonuses.hpPct + (input.skillHpPctAdd :: number))`
    - Else:
      `hpScale = aggregated.maxHP * (1 + bonuses.hpPct) * optionalMultiplier(input.skillHpMult)`
    - Round `math.floor(hpScale + 0.5)` and clamp non-negative finite as before.

### 4.4 `EquipmentTableLoader.luau`
- Add `BaseDamagePct = true` and `BaseHPPct = true` to `SKILL_STATS` (remove `MagicFindPct`, `Skill1Unlock`, `Skill2Unlock` from `SKILL_STATS` so removed stat types are rejected cleanly).
- In `parseSkillNode`, parse optional layout fields with safe defaults:
  - `tier = readOptionalPositiveInt(row, "Tier", 1)`
  - `nodeShape =` validate `"Circle" | "Square" | "Diamond"` (default `"Circle"` if missing/empty; reject invalid non-empty strings)
  - `posX = readOptionalFinite(row, "PosX", 0.5)` (clamped `0..1`)
  - `posY = readOptionalFinite(row, "PosY", 0.5)` (clamped `0..1`)
  - `iconId = readOptionalPositiveInt(row, "IconId", 9004)`

### 4.5 `EquipmentSessionDomain.luau` & `EquipmentRuntimeAdapter.luau`
- **`EquipmentSessionDomain`**:
  - Add `EquipmentSessionDomain.reconcileSkillState(profile, data) -> (DataConfig.PlayerProfile, boolean)`:
    - Computes `totalEarned = HunterLevelRules.getTotalEarnedSkillPoints(profile.hunterLevel, data.hunterLevelsByLevel)`.
    - Runs `SkillTreeRules.reconcileRanks(numericRanks(profile.skillRanks), data.skillNodesById, profile.hunterLevel, totalEarned)`.
    - If `reconciled.changed` or `profile.skillPoints ~= reconciled.remainingPoints`, returns cloned profile with updated `skillRanks = stringRanks(reconciled.ranks)` and `skillPoints = reconciled.remainingPoints`, plus `true`.
  - Add `EquipmentSessionDomain.applySkillTree(profile, data, proposedRanks: { [number]: number }) -> (boolean, DataConfig.PlayerProfile | string)`:
    - Computes `totalEarned = HunterLevelRules.getTotalEarnedSkillPoints(profile.hunterLevel, data.hunterLevelsByLevel)`.
    - Calls `SkillTreeRules.applySnapshot(profile.hunterLevel, totalEarned, data.skillNodesById, proposedRanks)`.
    - Commits `nextProfile.skillRanks = stringRanks(result.ranks)` and `nextProfile.skillPoints = result.remainingPoints`.
  - Add `EquipmentSessionDomain.resetSkillTree(profile, data) -> (boolean, DataConfig.PlayerProfile | string, number)`:
    - Computes `totalEarned` and current `spent` (via `reconcileRanks`).
    - Sets `nextProfile.skillRanks = {}` and `nextProfile.skillPoints = totalEarned`.
    - Returns `(true, nextProfile, spent)` (where `spent` is refunded SP count for client toast).
  - Update `resolveCombatStats`:
    - Call `SkillTreeRules.computeModifiers(numericRanks(profile.skillRanks), data.skillNodesById, activeWeaponType, profile.hunterLevel)`.
    - Pass `skillDamagePctAdd = skillModifiers.baseDamagePct` and `skillHpPctAdd = skillModifiers.baseHpPct` into `EquipmentStatsRules.computeTotalStats`.
  - Update `buildSnapshot`:
    - Derive `skillPoints` from `reconcileSkillState` so snapshots never show stale SP counts.
- **`EquipmentRuntimeAdapter`**:
  - Lazy require helper `local function dungeonAdapter()` (same pattern as `CombatRuntimeAdapter.luau`) to check `local function isInDungeon(userId: number): boolean return dungeonAdapter().getPlayerFloor(userId) ~= nil end`.
  - On `IdleLoopAdapter.onSessionReady`: run `EquipmentSessionDomain.reconcileSkillState(profile, loaded)` right after `ensureStarterWeapon` and commit if changed.
  - Register `"ApplySkillTree"` (`0.25s`) and `"ResetSkillTree"` (`0.35s`) in `RequestGate`.
  - Handle `"ApplySkillTree"`:
    1. Reject `"InDungeon"` if `isInDungeon(player.UserId)`.
    2. Parse `body.ranks` (table of string/number positive int keys -> non-negative int values, max 64 entries, reject malformed/NaN/Inf -> `"InvalidRank"`).
    3. Call `EquipmentSessionDomain.applySkillTree(profile, data, parsedRanks)`, `commitProfile`, `applyHumanoidHealth(player, player.Character, false)`, `fireResult(player, "ApplySkillTree", true, ...)`.
  - Handle `"ResetSkillTree"`:
    1. Reject `"InDungeon"` if `isInDungeon(player.UserId)`.
    2. Call `EquipmentSessionDomain.resetSkillTree(profile, data)`, `commitProfile`, `applyHumanoidHealth(player, player.Character, false)`, and fire result (include `refundedSkillPoints = refunded` in payload!).
  - Also guard legacy `"UpgradeSkillNode"` with `isInDungeon(player.UserId)` -> `"InDungeon"`.
  - Update `playerMagicFind` to return `0` cleanly (since `MagicFindPct` is removed from SkillTree).

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `HunterLevelDataSheet.txt` loads all 99 levels (`1..99`) cleanly; `getTotalEarnedSkillPoints(1) == 1`, `(5) == 5`, `(99) == 99`.
- [x] `SkillTreeDataSheet.txt` loads all 13 nodes cleanly with `Tier` (`1..5`), `NodeShape`, `PosX/PosY`, `IconId`, `MaxRank = 10` (`130` total ranks), and zero `PrereqNodeId`.
- [x] `SkillTreeRules.computeModifiers` auto-unlocks `skill1Unlocked` at `hunterLevel >= 5` and `skill2Unlocked` at `hunterLevel >= 10` without any unlock node.
- [x] Option B stats verified: `(Base + Gear) * (1 + SetPct + BaseDamage1% + BaseDamage2%)` and `(Base + Gear) * (1 + SetPct + BaseHP1% + BaseHP2%)` match exact expected values at rank 0, partial, and max (10/10 + 10/10 = +35%).
- [x] `reconcileRanks` safely drops deleted legacy nodes (`Id=1, 5, 12`), clamps ranks > `maxRank`, and refunds exact SP so total `spent + remaining == totalEarned`.
- [x] `applySnapshot` rejects `UnknownNode`, `InvalidRank` (negative/float/NaN/Inf), `HunterLevelTooLow`, `MaxRank`, and `InsufficientSkillPoints`; `resetRanks` clears all ranks and restores full `totalEarnedPoints`.
- [x] `DataConfig.default.skillPoints == 1` and `DataConfig.check(DataConfig.default) == true`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content checks + all `lune` tests).
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-109.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify Excel (.xlsx/.txt) files, WildHunter.csv, LocalizationKeys.luau, or build the new SkillTreeView GUI (that belongs to TASK-110).
Use a lazy require helper for DungeonRuntimeAdapter inside EquipmentRuntimeAdapter to avoid circular requires.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then report changed files and test summary concisely.
```

## 7. Result
- `verify.ps1`: `PASS 641/641 (75 files)`.
- Derived SP (`getTotalEarnedSkillPoints`), 13-node reconcile/apply/reset, Option B `(Base + Gear) * (1 + SetPct + SkillPct)`, and Lobby-only `ApplySkillTree` / `ResetSkillTree` (lazy `DungeonRuntimeAdapter`).
- New accounts start with `skillPoints = 1`. `magicFindBonus` stays `0`. Legacy skills tab maps `BaseDamagePct` / `BaseHPPct` to `Core` and still lists them until `TASK-110`.
- Excel, localization, and `SkillTreeView` were not modified.
