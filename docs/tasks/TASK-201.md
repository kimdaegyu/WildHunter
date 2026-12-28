# TASK-201: Server Integration — Clean Schema v6, Dummy EXP Authority, Floor Unlocks, Drop Overflow & Endgame Combat Modifiers

- **Owner**: Antigravity (`Gemini Neon`)
- **Recommended Model**: Antigravity `Gemini Neon` *(complex cross-system server persistence, combat authority, dungeon lifecycle, and attribute sync)*
- **Fallback Escalation**: Already assigned to Antigravity (`Gemini Neon`).
- **Status**: DONE (1073/1073 tests passing)
- **Pillar**: Infra | Idle | HackAndSlash | BossAction

## 1. Goal (1-2 sentences)
Wire the Hunter Level Revamp across server persistence (`DataConfig` clean Schema v6 dev reset), Lobby Training Dummy BigNum EXP & 15-tier visual fallbacks, Dungeon Boss clear progression (`highestClearedFloor`, `Create`/`Join` gating), unlocked-slot & `ItemStatLevel` drops with paid-boost overflow protection, and `Lv.50/75` Skill Tree combat modifiers.

## 2. Scope & Files
### Create / Modify
- `src/ServerScriptService/Server/Core/DataConfig.luau`
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau`
- `src/ServerScriptService/Server/Adapters/EquipmentRuntimeAdapter.luau`
- `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau`
- `tests/unit/DataConfig.spec.luau` (update for clean v6 defaults & field validation)

### Out of Scope (Do NOT touch)
- Do NOT implement `MarketplaceService` / `ProcessReceipt` in this ticket (handled cleanly in `TASK-202`; read `expPassTier` & `monthlyBoostExpiresAt` from profile via pure multiplier helpers so `TASK-202` plugs in seamlessly).
- Do NOT edit client HUD/VFX controllers (`TASK-203` & `TASK-204`).
- Do NOT delete existing legacy `masteryByWeapon` field definition in `DataConfig.luau` types (keep optional/unused).

## 3. Reference
- `docs/DATA_SCHEMA.md` (Clean Dev Reset Persistence Contract — Schema v6)
- `docs/ARCHITECTURE.md` (§4 Network, Instancing & Combat Authority Boundaries)

## 4. Specification & Data Contracts
1. **Clean Schema v6 Dev Reset (`DataConfig.luau`)**:
   - Bump DataStore namespace (`storeName` or `keyPrefix`, e.g., `WildHunter_Dev_v6`) and `SCHEMA_VERSION = 6` with clean default profile initialization (no v5->v6 migration code needed per confirmed pre-launch reset).
   - Add validated profile fields:
     - `highestClearedFloor: number` (`0..15`, default `0`)
     - `expPassTier: number` (`0..5`, default `0`)
     - `monthlyBoostExpiresAt: number` (`>= 0`, default `0`)
     - `processedReceipts: { [string]: number }` (default `{}`)
   - Add optional `itemLevel: number?` (`1..99`) to `ProfileWeapon`, `ProfileArmor`, `ProfileAccessory`.
   - Ensure `hunterExp` validation allows BigNum finite values `0 .. 1e250` (no 32-bit int clamp).
2. **Authoritative Dummy BigNum EXP & 15-Tier Prefab Fallback (`IdleLoopAdapter`, `LobbyWhiteboxAdapter`)**:
   - On Training Dummy auto-hit tick, award BigNum Hunter EXP (`DummyExpPerHit * DummyExpRateMult * ExpPassMult * MonthlyBoostMult * FriendMult`), run `HunterLevelRules.addExp`, persist state, and fire a `HunterLevelUp` server->client event carrying `{ oldLevel, newLevel, skillPointsGained, milestones, newlyUnlockedSlot }`.
   - Replicate player attributes: `HunterLevel`, `HunterExp`, `HunterRequiredExp`, `HunterExpRate` (live EXP/s while training, `0` otherwise), `HighestClearedFloor`, `ExpPassTier`, `MonthlyBoostExpiresAt`, `EquipInventoryOverflow` (`boolean`).
   - `LobbyWhiteboxAdapter.setPlotPenTier` & `setPlotDummyTier`: probe `ServerStorage.Prefabs` for `PenFence_Lv1..15` and `Dummy_Lv1..15` (`tier = math.ceil(dummyLv / 2)`), automatically falling back to `PenFence_Lv10` / `Dummy_Lv10` when `11..15` are not yet authored in Studio.
3. **Dungeon Entry, Boss Clear Progression & Overflow-Safe 2x Drops (`DungeonRuntimeAdapter`, `EquipmentRuntimeAdapter`)**:
   - Enforce `floor <= profile.highestClearedFloor + 1` on BOTH `CreateFloor` and `JoinFloor`.
   - Block dungeon entry if `#weapons + #armors + #accessories > EquipInventoryMaxTotal (200)` with clear error code `"EquipInventoryOverflow"`.
   - On Boss kill:
     - Update `profile.highestClearedFloor = math.max(profile.highestClearedFloor, floor)` and detect `newlyUnlockedSlot` (`B1..B11` clears unlock `B2..B12` slots).
     - Roll equipment & material drops using `unlockedSlots` and `floorMaxItemLv`.
     - If `monthlyBoostExpiresAt > now`: double Elite/Boss equipment & material drop rolls (`Elite 1->2`, `Boss 2->4`), while keeping Capture Cage drop strictly fixed at **`1`**.
     - Allow Boss & Elite drop insertion to **temporarily exceed `EquipInventoryMaxTotal (200)`** so paid/boss rewards are never silently dropped.
   - Disable legacy `Craft` remote handler cleanly (return `"CraftDisabledPendingEnhance"`) until the Equipment Enhancement revamp.
4. **Endgame Combat Modifiers (`CombatRuntimeAdapter`, `DungeonRuntimeAdapter`)**:
   - Remove `masteryDamageMult` (`1.0x`).
   - Apply `SkillTree` Tier 6 & 7 modifiers:
     - `SpecialDamagePct` -> multiplies `Special (Q)` motion value.
     - `KnockdownPct` -> multiplies Boss knockdown accumulation.
     - `OverdriveDurationPct` -> extends `FullChargeBuffSec`.
     - `BossDamagePct` -> multiplies final damage against `IsBoss` and `IsElite` targets.
     - `CritDamageAdd` -> adds to `BaseCritMultiplier` (`1.5 + critDamageAdd`).

## 5. Acceptance Criteria (Automated Tests Only)
- [x] `DataConfig` unit tests verify v6 defaults, BigNum `hunterExp` up to `1e250`, `itemLevel`, `highestClearedFloor`, `expPassTier`, `monthlyBoostExpiresAt`, and `processedReceipts`.
- [x] Automated server-domain / integration tests verify `Create`/`Join` floor cap, Boss clear slot unlock, overflow-safe 2x Boss/Elite drop rolls with fixed 1 Capture Cage, and Lv.50/75 combat modifier math.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0 (`stylua` + `selene` + content check + all `lune` tests).

## 6. Handoff Prompt (Copy & Paste)
> Executed directly in **Antigravity (`Gemini Neon`)**
```text
Implement docs/tasks/TASK-201.md directly in Antigravity (Gemini Neon), strictly within its Scope & Files and Data Contracts.
Verify with `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, then update Status in docs/tasks/TASK-201.md to DONE.
```
