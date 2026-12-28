# TASK-200: Pure Rules — BigNum EXP, Dummy EXP, Slot Unlocks, ItemLevel Scaling & Endgame Skill Hubs

- **Owner**: Cursor (`Grok 4.7 High`)
- **Recommended Model**: Cursor `Grok 4.7 High`
- **Fallback Escalation**: Escalate to Antigravity (`Gemini Neon`) directly if `Grok 4.7 High` fails verification after 1 retry.
- **Status**: DONE (1061/1061 tests, verify.ps1 exit 0)
- **Pillar**: Idle | HackAndSlash | BossAction

## 1. Goal (1-2 sentences)
Implement all 100% pure-Luau rules and table loaders for the Hunter Level Revamp: BigNum Hunter EXP & milestone detection, Training Dummy `DummyExpPerHit` + 15-tier visual fallback (`Pen Lv.1..15`, `Dummy Lv.1..30`), Floor-based equipment slot unlocks (`B1..B12`), `ItemStatLevel` gear scaling (`min(HunterLv, FloorMaxItemLv)`), `MasteryMult` removal, floor-clear dungeon gating (`Create` & `Join`), and `Lv.50/75` Skill Tree modifiers.

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/HunterLevelRules.luau`
- `src/ReplicatedStorage/Shared/Rules/EquipmentSlotUnlockRules.luau` *(new pure module)*
- `src/ReplicatedStorage/Shared/Rules/EquipmentDropRules.luau`
- `src/ReplicatedStorage/Shared/Rules/EquipmentAffixRules.luau`
- `src/ReplicatedStorage/Shared/Rules/EquipmentStatsRules.luau`
- `src/ReplicatedStorage/Shared/Rules/SkillTreeRules.luau`
- `src/ReplicatedStorage/Shared/Rules/PenWorldRules.luau`
- `src/ReplicatedStorage/Shared/Rules/DungeonSessionRules.luau`
- `src/ReplicatedStorage/Shared/Config/DungeonTableLoader.luau`
- `src/ReplicatedStorage/Shared/Config/EquipmentTableLoader.luau`
- `src/ServerScriptService/Server/Domain/IdleSessionDomain.luau`
- `src/ServerScriptService/Server/Domain/DungeonRuntimeDomain.luau`
- `src/ServerScriptService/Server/Domain/EquipmentSessionDomain.luau`
- `tests/unit/HunterLevelRules.spec.luau`, `tests/unit/EquipmentSlotUnlockRules.spec.luau` *(new)*, plus updates to affected unit tests (`EquipmentDropRules`, `EquipmentStatsRules`, `SkillTreeRules`, `DungeonSessionRules`, `IdleSessionDomain`).

### Out of Scope (Do NOT touch)
- Do NOT edit `DataConfig.luau`, `PlayerStore.luau`, `Server/Adapters/*`, or `StarterPlayer/*` client UI controllers (handled in `TASK-201`..`TASK-204`).
- Do NOT edit `.xlsx` or `.csv` files (completed in `TASK-199`).
- Do NOT use any Roblox engine globals (`game`, `workspace`, `RunService`, `Players`, `os.time()`, `math.random()`) inside `Shared/Rules/`, `Shared/Config/`, or `Server/Domain/`.

## 3. Reference
- Sibling dual-import rule from `AGENTS.md`: ALWAYS use `local Sibling = if script then require((script.Parent :: any).Sibling) else loadModule("./Sibling")` in pure modules.

## 4. Specification & Data Contracts
1. **`HunterLevelRules.luau` (BigNum EXP + Milestones)**:
   - Use `BigNumberRules.add` / `BigNumberRules.clamp` for `hunterExp` and `gainedExp` (supports up to `1e250`, safe against `NaN`/`Inf`/negative).
   - Export `MILESTONE_LEVELS = { [5] = true, [10] = true, [15] = true, [30] = true, [50] = true, [75] = true, [99] = true }`.
   - Export `HunterLevelRules.collectReachedMilestones(oldLevel: number, newLevel: number): { number }` returning ascending milestone levels crossed (`oldLevel < lv <= newLevel`).
2. **`EquipmentSlotUnlockRules.luau` (New Pure Module)**:
   ```luau
   export type UnlockableSlot =
       "Weapon" | "Charm"
       | "Head" | "Torso" | "Shoulder" | "Hands" | "Belt" | "Bracers" | "Legs" | "Feet"
       | "Necklace" | "Earring" | "RingL" | "RingR"

   function EquipmentSlotUnlockRules.getMaxAccessibleFloor(highestClearedFloor: number, totalFloors: number?): number
   function EquipmentSlotUnlockRules.getUnlockedSlots(highestClearedFloor: number, floorConfigs: { [number]: { unlockEquipSlot: string? } }): { [string]: boolean }
   function EquipmentSlotUnlockRules.isSlotUnlocked(slot: string, highestClearedFloor: number, floorConfigs: { [number]: { unlockEquipSlot: string? } }): boolean
   function EquipmentSlotUnlockRules.getNewlyUnlockedSlotOnClear(clearedFloor: number, floorConfigs: { [number]: { unlockEquipSlot: string? } }): string?
   ```
   - `Weapon` and `Charm` are ALWAYS unlocked (`true`).
   - Accessible floors = `1 .. math.min(totalFloors or 15, math.max(0, math.floor(highestClearedFloor)) + 1)`.
   - Every accessible floor's non-empty `unlockEquipSlot` is unlocked (`B1=Head` open at `highestClearedFloor = 0`; clearing `B1` unlocks `B2=Torso`, ..., clearing `B11` unlocks `B12=RingR`; clearing `B12..B15` unlocks no new slot).
3. **Training Dummy EXP & 15-Tier Visual Fallback (`IdleSessionDomain`, `PenWorldRules`)**:
   - Load `DummyExpPerHit` (fallback to `DummyMasteryPerHit` if absent) and `DummyPrefabName` (`Dummy_Lv1..15`) from `FacilityUpgradeDataSheet`.
   - Dummy hit awards `dummyExpPerHit * hits * dummyExpBonusMult * expPassMult * monthlyBoostMult` as Hunter EXP (no `masteryByWeapon` increment; **zero offline Dummy EXP**).
   - Export `PenWorldRules.resolvePenTierWithFallback(level: number, prefabName: string?, availablePrefabs: { [string]: boolean }?): string` and `PenWorldRules.resolveDummyTierWithFallback(level: number, prefabName: string?, availablePrefabs: { [string]: boolean }?): string`:
     - When `availablePrefabs` is supplied and the requested prefab (`PenFence_Lv11..15` or `Dummy_Lv11..15`) is missing, step down to the highest existing tier (`PenFence_Lv10` / `Dummy_Lv10`, down to `Lv1`).
4. **`ItemStatLevel` Gear Scaling & Unlocked-Slot Drop/Equip Gating**:
   - Export `EquipmentAffixRules.computeItemLevelMultiplier(itemLevel: number?, slope: number?): number` -> `1 + (math.max(1, math.floor(itemLevel or 1)) - 1) * (slope or 0.075)`.
   - `EquipmentDropRules.rollDrop` accepts `hunterLevel: number?`, `floorMaxItemLv: number?`, and `unlockedSlots: { [string]: boolean }?`:
     - Computes `itemLevel = math.clamp(math.min(hunterLevel or 1, floorMaxItemLv or 99), 1, 99)`.
     - Scales rolled continuous fixed/random stats (`AttackPower`, `MaxHP`, `Defense`) by `computeItemLevelMultiplier(itemLevel)` and stores `itemLevel` on the dropped `WeaponInstance` / `ArmorInstance` / `AccessoryInstance`.
     - Filters eligible armor/accessory drop pools strictly to `unlockedSlots` (mapping `"Ring"` template slot as eligible if `unlockedSlots.RingL == true or unlockedSlots.RingR == true`).
   - `EquipmentSessionDomain` rejects equipping any Armor or Accessory into a locked slot (`"SlotLocked"`).
   - `EquipmentStatsRules.computeTotalStats`: ignore/remove `masteryDamageMult` (always `1.0x`), accept `DummyExpRate` (aliasing legacy `DummyMasteryRate`), and apply `SkillTree` `critDamageAdd` to crit multiplier.
5. **Skill Tree Tier 6 & Tier 7 (`SkillTreeRules.luau`)**:
   - Add modifier fields: `specialDamagePct`, `knockdownPct`, `overdriveDurationPct`, `bossDamagePct`, `critDamageAdd` (all default `0`, additive per rank across all unlocked nodes).
6. **Dungeon Entry / Join Gating (`DungeonSessionRules.luau`, `DungeonRuntimeDomain.luau`, `DungeonTableLoader.luau`)**:
   - Parse `FloorMaxItemLv` and `UnlockEquipSlot` in `DungeonTableLoader`.
   - Both `Create` and `Join` validate `floor <= math.max(0, highestClearedFloor) + 1` (remove `hunterLevel >= unlockHunterLv` hard-lock; `unlockHunterLv` becomes advisory `recommendedHunterLv`).

## 5. Acceptance Criteria (Automated Tests Only)
- [ ] Unit tests cover BigNum `HunterLevelRules` (`1e17+`, NaN/Inf, milestones), `EquipmentSlotUnlockRules` (`B1..B15`, `Weapon`/`Charm` always open), `ItemStatLevel` cap (`Lv.50` on B1F -> `itemLevel = 10`), locked-slot drop & equip rejection, `DummyExpPerHit` & `Lv11..15 -> Lv10` fallback, `SkillTreeRules` Tier 6/7 modifiers, and `Create`/`Join` `floor <= highestClearedFloor + 1` gating.
- [ ] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content check + all `lune` tests).
- [ ] Zero Roblox engine globals inside `Shared/Rules/`, `Shared/Config/`, or `Server/Domain/`.

## 6. Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-200.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope. Do NOT update docs/HANDOFF.md unless adding an unresolved SSOT drift or Studio watchlist item.
Remember the sibling module dual-import pattern in AGENTS.md for every pure module under Shared/Rules and Server/Domain.
Iterate with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1 -Filter <keyword> -SkipContentCheck`, then run full `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` once until exit 0.
On `scripts/verify.ps1` exit 0, update `Status` in `docs/tasks/TASK-200.md` to `DONE` (with pass totals). Report changed files, exit code, and test totals concisely.
```
