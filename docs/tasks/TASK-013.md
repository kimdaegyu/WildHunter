# TASK-013: M5-E2a Server Equipment, Crafting & SkillTree Runtime + Combat & Dungeon Loot Wiring

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Status**: DONE
- **Pillar**: Idle / HackAndSlash / BossAction (Milestone M5-E2a — Server Runtime Adapters, Authoritative Combat Stat Integration & Persistent Dungeon/Boss Loot)

## 1. Goal (1-2 sentences)
Wire the verified `TASK-012` pure equipment domain (`EquipmentSessionDomain` + `EquipmentTableLoader` + `DataConfig` v2) into live server runtime adapters so crafting, equipping, skill-tree upgrades, `Humanoid.MaxHealth`, combat hit/dodge math, field-mob material drops, boss part-break rewards, and boss accessory/material/egg drops all persist end-to-end and replicate via `EquipmentStateSync` before building the Style 1 client modal UI in `TASK-014`.

## 2. Scope & Files
### Create
- `src/ServerScriptService/Server/Adapters/EquipmentRuntimeAdapter.luau` (thin server runtime adapter: `EquipmentAction` / `EquipmentStateSync` remotes, `RequestGate`, profile mutations via `IdleLoopAdapter`, character `Humanoid.MaxHealth` sync, combat stat lookup, and persistent material/boss loot grants)

### Modify
- `src/ReplicatedStorage/Shared/Config/RemoteNames.luau` — add `EquipmentAction = "EquipmentAction"` and `EquipmentStateSync = "EquipmentStateSync"`.
- `src/ServerScriptService/Server/Domain/CombatSessionDomain.luau` — add optional `equipmentStats: CombatEquipmentStats?` to `HitValidationInput` and `partBreakDamage: number` to `HitValidationResult` (100% pure Luau, 100% backward-compatible with all existing tests).
- `src/ServerScriptService/Server/Domain/FieldMobDomain.luau` — extract & export pure `FieldMobDomain.rollMonsterDrops(monster, rng)` and reuse it inside `applyPlayerCleave` so `DungeonRuntimeAdapter` can roll boss `MatDrops` + `EggDrop` through the exact same pure helper.
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau` — expose minimal single-source profile bridges (`getProfile`, `updateProfile`, `onSessionReady`), and fix `grantHunterExp` so `profile.skillPoints` is preserved and incremented on level-up.
- `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau` — query `EquipmentRuntimeAdapter.resolvePlayerCombat(userId, weaponType)` for `onHitDummy`, `onHitBoss`, `onHitMobs`, and `onDodge` (applying equipment/skill damage, crit rate, crit damage, stun, part-break, gauge gain, and dodge cooldown modifiers); pass `result.partBreakDamage` to `DungeonRuntimeAdapter.applyPlayerBossHit`.
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` — persist field-mob `outcome.droppedItems` via `EquipmentRuntimeAdapter.grantMaterials`, award boss part-break `outcome.bonusDrop` materials to encounter participants, and on `outcome.bossKilled` award each participant Hunter EXP + Skill Points, rolled boss materials + boss egg (`FieldMobDomain.rollMonsterDrops`), and a rolled boss accessory (`EquipmentRuntimeAdapter.grantBossAccessory`) + `FieldLootNotify` feedback.
- `src/ServerScriptService/Server/ServerBootstrap.server.luau` — initialize `EquipmentRuntimeAdapter.init()` after `IdleLoopAdapter.init(boot)` and before `CombatRuntimeAdapter.init()` / `DungeonRuntimeAdapter.init(boot)`.
- `tests/unit/CombatSessionDomain.spec.luau` — add tests for `equipmentStats` integration, starter weapon damage floor, no mastery double-counting, crit damage bonus, stun/part-break multipliers, and skill-tree `gaugeGainMult`.
- `tests/unit/FieldMobDomain.spec.luau` — add deterministic unit tests for `FieldMobDomain.rollMonsterDrops` using `MonsterDataSheet` `AshWyvern` (`101`) and edge cases (`chance = 0`, `min > max`, `eggDropId = nil`).

### Out of Scope (Do NOT touch)
- Client Style 1 Equipment / Crafting / SkillTree modal UI, Left-Middle Rail buttons, `ResponsiveUiRules`, and `src/localization/WildHunter.csv` UI strings (`TASK-014` / M5-E2b will deliver all client UI & localization).
- `DataConfig.luau`, `EquipmentTableLoader.luau`, `EquipmentSessionDomain.luau`, `.xlsx` data sheets, and existing M1–M4 pure rule modules.

## 3. Mandatory Harness & Dependency Rules
- **Pure Logic Boundary**: `CombatSessionDomain.luau` and `FieldMobDomain.luau` MUST remain 100% pure Luau with `--!strict` (ZERO `game`, `workspace`, `Players`, `RunService`, `Instance`, `task`, `HttpService`).
- **Acyclic Adapter DAG (NO circular `require`)**:
  - `IdleLoopAdapter` requires NO other feature adapter (keeps only `LobbyWhiteboxAdapter`, `Core`, `Domain`).
  - `EquipmentRuntimeAdapter` requires `IdleLoopAdapter` only.
  - `CombatRuntimeAdapter` and `DungeonRuntimeAdapter` may require `IdleLoopAdapter` and `EquipmentRuntimeAdapter`.
  - Use `IdleLoopAdapter.onSessionReady(callback)` so `EquipmentRuntimeAdapter` receives join-ready notifications without `IdleLoopAdapter` requiring `EquipmentRuntimeAdapter`.
- **Single Profile SSOT**: `IdleLoopAdapter` remains the sole owner of `session.profile` and `DocumentService:SetCache(...)`. Every mutation from `EquipmentRuntimeAdapter` MUST flow through `IdleLoopAdapter.updateProfile(userId, nextProfile)` after verifying `DataConfig.check(nextProfile) == true`.
- **Anti-Exploit Remote Validation**: Every `EquipmentAction` payload MUST be rate-limited via `RequestGate` and strictly type-checked (`finite`, integer IDs, bounded non-empty UID strings `<= 80` chars, valid slot enums). Never trust client-sent stats, prices, or drop results.

## 4. Specification & Data Contracts

### 4.1 `src/ReplicatedStorage/Shared/Config/RemoteNames.luau`
Add:
```luau
EquipmentAction = "EquipmentAction",
EquipmentStateSync = "EquipmentStateSync",
```

### 4.2 `src/ServerScriptService/Server/Domain/CombatSessionDomain.luau` (Pure Luau)
Add exported type and optional input field (all existing callers omitting `equipmentStats` MUST behave identically):
```luau
export type CombatEquipmentStats = {
	totalDamage: number, -- Pre-scaled output from EquipmentStatsRules.computeTotalStats (already includes mastery + skillDamageMult + set bonuses)
	criRate: number, -- Clamped 0..1 from totalStats.criRate
	critDamageAdd: number?, -- Additive crit multiplier bonus (default 0 -> 1.5x base crit)
	stunMult: number?, -- Multiplier on move.stunDamage (default 1)
	partBreakMult: number?, -- Multiplier on part-break damage (default 1)
	gaugeGainMult: number?, -- SkillTree CombatModifiers.gaugeGainMult (default 1)
	useStarterWeaponFloor: boolean?, -- True when player has no matching crafted weapon equipped; floors baseAttack at stats.baseDamage * masteryMult
}
```
Extend `HitValidationInput` with `equipmentStats: CombatEquipmentStats?`, and extend `HitValidationResult` with `partBreakDamage: number`.

Exact resolution rules inside `CombatSessionDomain.validateAndResolveHit`:
1. **No Mastery Double-Counting**:
   - When `input.equipmentStats == nil` (legacy path):
     - `baseAttack = stats.baseDamage`
     - `idlePowerMultiplier = 1 + (mastery * pct / 100)`
     - `effectiveCriRate = stats.baseCriRate`
     - `critMultiplier = 1.5` (default in `DamageRules`)
     - `stunMult = 1`, `partBreakMult = 1`, `gaugeGainMult = config.modifiers.gaugeGainMult`
   - When `input.equipmentStats ~= nil`:
     - `masteryMult = 1 + (mastery * pct / 100)`
     - `totalDmg = finiteNonNeg(eq.totalDamage, 0)`
     - If `eq.useStarterWeaponFloor == true`, `effectiveAttack = math.max(totalDmg, stats.baseDamage * masteryMult)` else `effectiveAttack = totalDmg`.
     - Pass `baseAttack = effectiveAttack` and **`idlePowerMultiplier = 1`** to `DamageRules.calculateHit` (never multiply `masteryMult` a second time!).
     - `effectiveCriRate = math.clamp(finiteNonNeg(eq.criRate, 0), 0, 1)`
     - `critMultiplier = 1.5 + finiteNonNeg(eq.critDamageAdd, 0)`
     - `stunMult = finiteNonNeg(eq.stunMult, 1)`
     - `partBreakMult = finiteNonNeg(eq.partBreakMult, 1)`
     - `gaugeGainMult = finiteNonNeg(eq.gaugeGainMult, config.modifiers.gaugeGainMult)`
2. **4-Axis Outputs**:
   - `stunDamage = if hit.evaded then 0 else move.stunDamage * stunMult`
   - `knockdownDamage = if hit.evaded then 0 else move.knockdownDamage`
   - `partBreakDamage = if hit.evaded then 0 else hit.damage * move.partBreakMult * partBreakMult` (default `move.partBreakMult` to `1` if missing/non-finite).

### 4.3 `src/ServerScriptService/Server/Domain/FieldMobDomain.luau` (Pure Luau)
Export:
```luau
export type MonsterDropResult = {
	droppedEggIds: { number },
	droppedItems: { ItemDrop },
}

function FieldMobDomain.rollMonsterDrops(
	monster: DungeonTableLoader.MonsterConfig,
	rng: () -> number
): MonsterDropResult
```
- Rolls `monster.eggDropId` when `monster.eggDropId ~= nil and monster.eggDropChance > 0 and rng() < monster.eggDropChance`.
- Rolls each entry in `monster.matDrops` when `entry.chance > 0 and rng() < entry.chance`, accumulating merged counts via `addDrop`.
- Reuse `FieldMobDomain.rollMonsterDrops` inside `FieldMobDomain.applyPlayerCleave` so field mobs and bosses share one single drop-rolling implementation.

### 4.4 `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau`
Add minimal profile bridge APIs (keeping all existing public functions intact):
- `IdleLoopAdapter.getProfile(userId: number): DataConfig.PlayerProfile?` — returns a cloned profile (`IdleSessionDomain.cloneProfile(session.profile)`) or `nil` if no open session.
- `IdleLoopAdapter.updateProfile(userId: number, nextProfile: DataConfig.PlayerProfile, syncIdleHud: boolean?): boolean` — verifies session is open and `DataConfig.check(nextProfile) == true`; calls `commitProfile(session, IdleSessionDomain.cloneProfile(nextProfile))`; if `syncIdleHud ~= false`, calls `pushState(session)`.
- `IdleLoopAdapter.onSessionReady(callback: (player: Player) -> ()): () -> ()` — registers a listener invoked right after a player's `Session` is created & committed in `onPlayerAdded` (and immediately defers for already-active sessions if registered after join); returns an unsubscribe closure.
- Fix `IdleLoopAdapter.grantHunterExp(userId, amount)`: pass `skillPoints = session.profile.skillPoints` into `HunterLevelRules.addExp`, clone via `IdleSessionDomain.cloneProfile(session.profile)`, write `hunterLevel`, `hunterExp`, AND `skillPoints` back before `commitProfile`.

### 4.5 `src/ServerScriptService/Server/Adapters/EquipmentRuntimeAdapter.luau`
Thin Roblox server adapter owning `EquipmentAction` and `EquipmentStateSync`:
- Loads `EquipmentTableLoader.build(...)` from `TableData.rows(...)` for all 8 sheets (`WeaponDataSheet`, `ArmorPartDataSheet`, `ArmorSetDataSheet`, `AccessoryDataSheet`, `SkillTreeDataSheet`, `GradeDataSheet`, `HunterLevelDataSheet`, `ItemDataSheet`) and reads `MasteryDamagePctPerPoint` from `ConstDataSheet` (default `1`).
- Creates/ensures `Remotes.EquipmentAction` and `Remotes.EquipmentStateSync`.
- Rate limits `EquipmentAction` via `RequestGate` (`RequestSync = 0.25`, `CraftWeapon = 0.35`, `CraftArmor = 0.35`, `EquipWeapon = 0.2`, `EquipArmor = 0.2`, `EquipAccessory = 0.2`, `UpgradeSkillNode = 0.25`; `Capacity = 12`, `RefillPerSecond = 6`).
- Supported `EquipmentAction` commands (strictly validated; sends `EquipmentStateSync` with `{ snapshot = EquipmentSnapshot, lastAction = action, ok = ok, reason = reason, craftedWeapon = ..., craftedArmor = ... }`):
  - `"RequestSync"` -> pushes fresh `EquipmentSnapshot`.
  - `"CraftWeapon"` (`{ templateId: number }`) -> `EquipmentSessionDomain.craftWeapon(..., newUid("wpn"), rng)` -> commits via `IdleLoopAdapter.updateProfile`.
  - `"CraftArmor"` (`{ templateId: number }`) -> `EquipmentSessionDomain.craftArmor(..., newUid("arm"), rng)` -> commits via `IdleLoopAdapter.updateProfile`.
  - `"EquipWeapon"` (`{ weaponUid: string? }`) -> `EquipmentSessionDomain.equipWeapon(...)` -> commits; if a weapon is equipped, syncs `IdleLoopAdapter.setActiveWeapon(userId, equippedWeapon.weaponType)`.
  - `"EquipArmor"` (`{ slot: string, armorUid: string? }`) -> `EquipmentSessionDomain.equipArmor(...)` -> commits + updates character `Humanoid.MaxHealth`.
  - `"EquipAccessory"` (`{ equipSlot: string, accessoryUid: string? }`) -> `EquipmentSessionDomain.equipAccessory(...)` -> commits + updates character `Humanoid.MaxHealth`.
  - `"UpgradeSkillNode"` (`{ nodeId: number }`) -> `EquipmentSessionDomain.upgradeSkillNode(...)` -> commits + updates character `Humanoid.MaxHealth`.
- **Character HP Sync**:
  - Hooks `Players.PlayerAdded` / `player.CharacterAdded` and `IdleLoopAdapter.onSessionReady`.
  - Applies `humanoid.MaxHealth = math.max(100, resolved.totalStats.hp)` while preserving current HP ratio (`Health = math.clamp(ratio * newMax, 1, newMax)` if alive; full HP on fresh spawn).
- **Public Server APIs**:
  ```luau
  export type PlayerCombatContext = {
  	equipmentStats: CombatSessionDomain.CombatEquipmentStats,
  	dodgeCooldownMult: number, -- Effective combined multiplier: math.max(0.2, skillModifiers.dodgeCooldownMult * (1 - totalStats.dodgeCooldownReduceAdd))
  	maxHp: number,
  }

  function EquipmentRuntimeAdapter.init()
  function EquipmentRuntimeAdapter.pushState(userId: number)
  function EquipmentRuntimeAdapter.resolvePlayerCombat(userId: number, activeWeaponType: CraftingRules.WeaponType): PlayerCombatContext?
  function EquipmentRuntimeAdapter.grantMaterials(userId: number, drops: { EquipmentSessionDomain.MaterialDelta }): boolean
  function EquipmentRuntimeAdapter.grantHunterExp(userId: number, amount: number): (boolean, number, number)
  function EquipmentRuntimeAdapter.grantBossAccessory(userId: number, bossMonsterId: number): (boolean, DataConfig.ProfileAccessory?)
  ```
  - **Anti-Mismatch Rule in `resolvePlayerCombat`**: If `profile.equippedWeaponUid` points to a weapon whose `weaponType ~= activeWeaponType`, evaluate `EquipmentSessionDomain.resolveCombatStats` with a shallow copy where `equippedWeaponUid = nil` (without mutating saved profile!) and set `useStarterWeaponFloor = true`, so hotbar-swapping to an uncrafted weapon class cannot inherit another weapon class's crafted damage. When `equippedWeaponUid == nil`, also set `useStarterWeaponFloor = true`. When a matching crafted weapon is equipped, set `useStarterWeaponFloor = false`.

### 4.6 Combat & Dungeon Adapter Integration
1. **`CombatRuntimeAdapter.luau`**:
   - In `onHitDummy`, `onHitBoss`, `onHitMobs`: fetch `local combatCtx = EquipmentRuntimeAdapter.resolvePlayerCombat(player.UserId, state.weaponType)` and pass `equipmentStats = if combatCtx ~= nil then combatCtx.equipmentStats else nil` into `CombatSessionDomain.validateAndResolveHit`.
   - In `onHitBoss`: pass `partBreakDamage = result.partBreakDamage` (instead of recalculating `result.damage * partBreakMult`).
   - In `onDodge`: read `dodgeCooldownMult` from `EquipmentRuntimeAdapter.resolvePlayerCombat(player.UserId, weaponType)` (falling back to `config.modifiers.dodgeCooldownMult`) and clamp cooldown `>= 0.2s` so SkillTree (`NimbleRoll`) + set bonuses visibly shorten dodge cooldown.
2. **`DungeonRuntimeAdapter.luau`**:
   - In `applyPlayerMobCleave` (`outcome.killedCount > 0`):
     - Call `EquipmentRuntimeAdapter.grantHunterExp(player.UserId, outcome.totalHunterExp)` instead of `IdleLoopAdapter.grantHunterExp` (awards both Hunter EXP + Skill Points and pushes `EquipmentStateSync` + updates `MaxHealth` on level-up).
     - If `#outcome.droppedItems > 0`, call `EquipmentRuntimeAdapter.grantMaterials(player.UserId, outcome.droppedItems)` so farmed materials persist in DataStore v2!
   - In `applyPlayerBossHit`:
     - If `outcome.bonusDrop ~= nil` (part break reward): grant `{ { itemId = outcome.bonusDrop.itemId, count = outcome.bonusDrop.count } }` to every participant in `outcome.participantUserIds` (fallback to `{ player.UserId }` if empty) via `EquipmentRuntimeAdapter.grantMaterials` and fire `FieldLootNotify` with `items = { outcome.bonusDrop }`.
     - If `outcome.bossKilled`: look up `floorCfg = data.floorsByNumber[floorNumber]` and `bossMonster = data.monstersById[floorCfg.bossMonsterId]`. For each `userId` in `outcome.participantUserIds`:
       - Grant Hunter EXP + Skill Points via `EquipmentRuntimeAdapter.grantHunterExp(userId, outcome.hunterExpReward)`.
       - Roll boss drops via `FieldMobDomain.rollMonsterDrops(bossMonster, rng)` -> persist `droppedItems` via `EquipmentRuntimeAdapter.grantMaterials`, place `droppedEggIds` via `IdleLoopAdapter.grantDroppedEgg`.
       - Roll boss accessory via `EquipmentRuntimeAdapter.grantBossAccessory(userId, floorCfg.bossMonsterId)`.
       - Fire `FieldLootNotify` to that participant (anchored at boss position) with `{ x, y, z, hunterExp, placedEggIds, penFullEggIds, items, accessory = droppedAccessory }`!

## 5. Edge Cases to Cover in Tests
1. `tests/unit/CombatSessionDomain.spec.luau`:
   - **Legacy compatibility**: omitting `equipmentStats` produces the exact same damage, crit, stun, gauge, and cooldown results as before, plus `partBreakDamage == damage * move.partBreakMult`.
   - **No mastery double-counting**: passing `equipmentStats = { totalDamage = 120, criRate = 0, useStarterWeaponFloor = false }` with `masteryPoints = 500` computes damage from `120` directly (NOT `120 * 6`).
   - **Starter weapon floor**: passing `equipmentStats = { totalDamage = 15, criRate = 0.08, useStarterWeaponFloor = true }` with `Greatsword` (`baseDamage = 48`) and `masteryPoints = 100` (`2x`) floors effective attack at `96` (`48 * 2`), while `totalDamage = 200` uses `200`.
   - **Set & SkillTree combat modifiers**: `critDamageAdd = 0.25` yields `1.75x` crit multiplier; `stunMult = 1.25` scales `stunDamage`; `partBreakMult = 1.25` scales `partBreakDamage`; `gaugeGainMult = 1.2` scales `combatGauge` gain; `targetHasIFrame = true` zeros `damage`, `stunDamage`, `knockdownDamage`, and `partBreakDamage`.
   - **Sanitization**: `NaN`, `math.huge`, and negative values in `equipmentStats` never produce `NaN`, `Inf`, or negative damage/gauge.
2. `tests/unit/FieldMobDomain.spec.luau`:
   - `FieldMobDomain.rollMonsterDrops` on real `MonsterDataSheet` `AshWyvern` (`101`) with deterministic low/high RNG returns expected `WyvernBossEgg` (`503`) and merged material drops (`101`, `102`, `105`).
   - Handles `eggDropId = nil`, `chance = 0`, and `minCount == maxCount` cleanly without mutating `monster`.

## 6. Acceptance Criteria (Automated Tests Only)
- [x] `CombatSessionDomain.luau` and `FieldMobDomain.luau` remain 100% pure Luau with `--!strict` (zero Roblox globals).
- [x] Zero circular `require` between server adapters (`IdleLoopAdapter` <- `EquipmentRuntimeAdapter` <- `CombatRuntimeAdapter` / `DungeonRuntimeAdapter`).
- [x] All `tests/unit/CombatSessionDomain.spec.luau` and `tests/unit/FieldMobDomain.spec.luau` happy paths & edge cases pass.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits `0` (`stylua` + `selene` + `content-check` + `lune`).
