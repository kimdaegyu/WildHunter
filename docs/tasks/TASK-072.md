# TASK-072: Runtime Combat & Idle Wiring for All 11 Hybrid Equipment Stats

- **Owner**: Cursor (Implementation) / Antigravity (Spec & Review)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: BossAction / HackAndSlash / Idle

## 1. Goal (1-2 sentences)
Wire all remaining continuous and staged equipment stats (and their MAX-level perks) into authoritative combat and idle runtime paths: `Defense` damage mitigation, `Focus` (charge reduction + DualBlades gauge + Lv.3 full-charge +10%), `MoveSpeed` (Lv.1–3 + Lv.3 Lobby non-combat +10%), `EvadeDistance` (Lv.1–3 + wall raycast + Lv.3 post-roll haste), `EnergyGain` (Lv.1–3 + Lv.3 in-combat +2/s regen), `SkillHealBonus` (Lv.1–3 + Lv.3 Special super-armor & overheal 50% shield), `EnclosureGoldRate` (Lv.1–5 + Lv.5 offline cap +25%), and `DummyMasteryRate` (Lv.1–5 + Lv.5 free lobby dummy Special).

## 2. Scope & Files
### Create / Modify
- `src/ReplicatedStorage/Shared/Rules/DamageRules.luau` *(add optional `defenseConstant: number?` on `HitContext`, defaulting to `100` for backward compatibility so existing tests stay green while `K = 250` callers pass `250`)*
- `src/ReplicatedStorage/Shared/Rules/PenIdleRules.luau` *(accept optional `goldBonusMult: number?` on `calculateGoldPerSec` and optional `goldBonusMult: number?`, `offlineCapMult: number?` on `accrueGold`)*
- `src/ReplicatedStorage/Shared/Rules/MasteryRules.luau` *(accept optional `masteryBonusMult: number?` on `applyDummyHit`)*
- `src/ReplicatedStorage/Shared/Rules/CombatActionFSM.luau` *(accept optional `evadeDistanceMult: number?`, `focusChargeReduce: number?`, `freeSpecial: boolean?` on `CombatConfig`; emit `"DodgeEnded"` when dodge finishes)*
- `src/ServerScriptService/Server/Domain/IdleSessionDomain.luau` *(add optional `idleBonuses: IdleBonusOptions?` on `onJoin`, `tick`, `hitDummy`, and `buildSnapshot` so `EnclosureGoldRate` and `DummyMasteryRate` flow cleanly through pure domain transitions)*
- `src/ServerScriptService/Server/Domain/CombatSessionDomain.luau` *(add pure helpers for incoming `Defense` + overheal `Shield` mitigation, `SkillHealBonus` heal+shield math, `EnergyGain` Lv.3 combat regen, `Focus` Lv.3 full-charge/empowered `+10%` damage, and `startSpecial(..., freeSpecial?)`)*
- `src/ServerScriptService/Server/Adapters/EquipmentRuntimeAdapter.luau` *(combine `EnergyGain` + DualBlades `Focus` into `gaugeGainMult`, forward `focusMaxPerkActive` / `skillHealBonusMult` / `skillHealMaxPerkActive` / `energyGainMaxPerkActive` in `CombatEquipmentStats`, replicate player attributes `EquipDefense` / `MoveSpeedMult` / `MoveSpeedNonCombatBonus` / `EvadeDistMult` / `EvadePostHasteActive` / `FocusChargeReduce` / `DummyFreeSpecialActive`, and expose `resolveIdleBonuses(userId)`)*
- `src/ServerScriptService/Server/Adapters/CombatRuntimeAdapter.luau` *(expose authoritative `applyIncomingDamageToPlayer`, track `lastCombatAt` + `InCombat` attribute + `TempShield` attribute, grant `SkillHealBonus` Lv.3 Special super-armor & overheal shield, run `EnergyGain` Lv.3 heartbeat combat regen, and gate `DummyMasteryRate` Lv.5 free Special to 1F Lobby + PVP Off + within `16` studs of owned Training Dummy)*
- `src/ServerScriptService/Server/Adapters/DungeonRuntimeAdapter.luau` *(replicate `ActiveDungeonFloor` attribute (`floorNumber` on enter, `0` on lobby return/join) and route boss + field mob player damage through `CombatRuntimeAdapter.applyIncomingDamageToPlayer`)*
- `src/ServerScriptService/Server/Adapters/IdleLoopAdapter.luau` *(lazy-require `EquipmentRuntimeAdapter` — do NOT add a top-level static require because `EquipmentRuntimeAdapter` already requires `IdleLoopAdapter` — and pass `resolveIdleBonuses(userId)` into `IdleSessionDomain.onJoin`, `tick`, `hitDummy`, and `buildSnapshot`)*
- `src/StarterPlayer/StarterPlayerScripts/Client/CombatController.client.luau` *(apply `MoveSpeed` + Lv.3 Lobby non-combat `+10%` + `EvadeDistance` Lv.3 `1.5s` `+15%` haste onto base `16` WalkSpeed, sync `evadeDistanceMult` / `focusChargeReduce` / `freeSpecial` into FSM & charge bar, and raycast wall collision guard during dodge movement)*
- Update / add unit tests in `tests/unit/DamageRules.spec.luau`, `tests/unit/PenIdleRules.spec.luau`, `tests/unit/MasteryRules.spec.luau`, `tests/unit/CombatActionFSM.spec.luau`, `tests/unit/CombatSessionDomain.spec.luau`, and `tests/unit/IdleSessionDomain.spec.luau`.

### Out of Scope (Do NOT touch)
- `DataConfig.luau` / `EquipmentAffixRules.luau` (`TASK-068..069`).
- `SkillTreeDataSheet.xlsx` / `SkillTreeRules.luau` (`TASK-070`).
- `EquipmentDropRules.luau` / Diablo loot drop tables (`TASK-071`).
- 14-slot HUD visual redesign (`TASK-073`; `TempShield` attribute is replicated here for `TASK-073` HUD consumption).

## 3. Reference (Optional — KDS Reuse)
- Follows exact formulas in `docs/GDD.md` (§4.1) and `docs/DATA_SCHEMA.md` (§1 `ConstDataSheet` keys).
- Reuse `EquipmentAffixRules.computeDefenseMultiplier(defense, K)` and `EquipmentAffixRules.getFocusDualBladesGaugeBonus(effectiveLevel)` — do not duplicate those formulas.

## 4. Specification & Data Contracts

### 4.1 Pure Formula & Domain Contracts

1. **`DamageRules.luau` (`K = 250` Support)**:
   - Add optional `defenseConstant: number?` to `HitContext`.
   - Use `local k = if finitePositive(ctx.defenseConstant) then ctx.defenseConstant else DEFENSE_CONSTANT` (`DEFENSE_CONSTANT = 100` stays unchanged as default so legacy tests pass untouched; callers for player defense pass `250`).

2. **`Defense` Mitigation + Temporary Overheal `Shield` (`CombatSessionDomain.luau`)**:
   ```luau
   export type TempShieldState = {
   	amount: number,
   	expiresAt: number,
   }

   export type IncomingDamageResult = {
   	mitigatedDamage: number,
   	shieldAbsorbed: number,
   	hpDamage: number,
   	nextShield: TempShieldState?,
   }

   function CombatSessionDomain.resolvePlayerIncomingDamage(
   	rawDamage: number,
   	defense: number,
   	defenseConstantK: number?,
   	shield: TempShieldState?,
   	now: number
   ): IncomingDamageResult
   ```
   - If `rawDamage <= 0` or non-finite, return `{ mitigatedDamage = 0, shieldAbsorbed = 0, hpDamage = 0, nextShield = activeShieldOrNil }`.
   - `mitigated = math.max(1, math.floor(rawDamage * EquipmentAffixRules.computeDefenseMultiplier(defense, defenseConstantK or 250) + 0.5))`.
   - Expire `shield` if `shield == nil or shield.amount <= 0 or now >= shield.expiresAt`.
   - Otherwise `absorbed = math.min(shield.amount, mitigated)`, `remaining = shield.amount - absorbed`, `hpDamage = mitigated - absorbed`, and `nextShield = if remaining > 0 then { amount = remaining, expiresAt = shield.expiresAt } else nil`.

3. **`Focus` (Lv.1–3)**:
   - **`CombatActionFSM.CombatConfig`**: add optional `focusChargeReduce: number?`, `evadeDistanceMult: number?`, `freeSpecial: boolean?`.
   - In `chargeThreshold(config, slot)`: when `config.weaponType ~= "DualBlades"`, multiply `move.chargeSec * chargeTimeMult` by `math.max(0.50, 1 - clampedFocusReduce)` (`0.90 / 0.80 / 0.70`). For `DualBlades`, `focusChargeReduce` does NOT alter charge time.
   - In `EquipmentRuntimeAdapter.resolvePlayerCombat`:
     - Base `energyMult = 1 + stages.EnergyGain.effectValue` (`1.0 / 1.15 / 1.30 / 1.45`).
     - If `activeWeapon == "DualBlades"`, add `EquipmentAffixRules.getFocusDualBladesGaugeBonus(stages.Focus.effectiveLevel)` (`+0.15 / +0.30 / +0.45`) to `energyMult`.
     - Combine with `skill.gaugeGainMult`: `gaugeGainMult = finiteNonNeg(skill.gaugeGainMult, 1) * energyMult`.
   - **MAX Perk (Lv.3)** in `CombatSessionDomain.validateAndResolveHit`:
     - Add optional `focusMaxPerkActive: boolean?` to `CombatEquipmentStats`.
     - When `equipment.focusMaxPerkActive == true` and not `hit.evaded` and `(isMaxCharge or fullChargeBuffApplied)`: multiply `damage` and `partBreakDamage` by `1.10` (rounded cleanly / finite non-neg).

4. **`EvadeDistance` (Lv.1–3) & `CombatActionFSM` `"DodgeEnded"`**:
   - In `CombatActionFSM.advanceDodge`:
     - Pass `events` into `advanceDodge`.
     - Scale `dodgeDist = config.dodgeMoveDist * positiveMult(config.evadeDistanceMult, 1)` (`+15% / +30% / +45%`), keeping `config.dodgeDurationSec` unchanged.
     - When `working.phaseElapsed + EPS >= duration`, `table.insert(events, "DodgeEnded")` before returning `enterIdle(working), slice`.

5. **`EnergyGain` (Lv.1–3) & Passive Combat Regen (`CombatSessionDomain.luau`)**:
   ```luau
   function CombatSessionDomain.stepEnergyRegen(
   	state: CombatantState,
   	gaugeMax: number,
   	energyMaxPerkActive: boolean,
   	inCombat: boolean,
   	dt: number
   ): CombatantState
   ```
   - When `energyMaxPerkActive == true` and `inCombat == true` and finite `dt > 0` and `gaugeMax > 0`: add `2 * dt` to `combatGauge` (clamped to `[0, gaugeMax]`). Otherwise return a clean copy unchanged.

6. **`SkillHealBonus` (Lv.1–3) & Overheal Shield (`CombatSessionDomain.luau`)**:
   ```luau
   export type SpecialHealResult = {
   	hpHealed: number,
   	shieldGranted: number,
   	nextShield: TempShieldState?,
   }

   function CombatSessionDomain.computeSpecialHealAndShield(
   	actualHpLost: number,
   	lifestealPct: number?,
   	evaded: boolean?,
   	currentHp: number,
   	maxHp: number,
   	maxHealPctOfMaxHp: number,
   	hitCount: number,
   	skillHealBonusMult: number?,
   	maxPerkActive: boolean?,
   	existingShield: TempShieldState?,
   	now: number
   ): SpecialHealResult
   ```
   - `healMult = math.max(1, finiteOr(skillHealBonusMult, 1))` (`1.0 / 1.20 / 1.40 / 1.60`).
   - `baseRaw = CombatSessionDomain.computeSpecialLifesteal("Special", actualHpLost, lifestealPct, evaded)` -> `rawHeal = baseRaw * healMult`.
   - Per-tick cap scales proportionally: `tickCap = (maxHp * math.clamp(maxHealPctOfMaxHp, 0, 1) * healMult) / math.max(1, math.floor(hitCount))`.
   - `cappedRaw = math.min(rawHeal, tickCap)`.
   - `missing = math.max(0, maxHp - currentHp)`.
   - `hpHealed = math.min(cappedRaw, missing)`.
   - Active existing shield (if `existingShield ~= nil and existingShield.amount > 0 and now < existingShield.expiresAt`) is preserved; otherwise `0`.
   - **MAX Perk (Lv.3)**: if `maxPerkActive == true` and `cappedRaw > missing`:
     - `overheal = cappedRaw - missing`
     - `shieldCap = maxHp * 0.25`
     - `shieldAdd = overheal * 0.50`
     - `newAmount = math.min(shieldCap, activeExistingAmount + shieldAdd)`
     - `shieldGranted = math.max(0, newAmount - activeExistingAmount)`
     - `nextShield = if newAmount > 0 then { amount = newAmount, expiresAt = now + 8.0 } else nil`.
   - Also in `CombatRuntimeAdapter.onSpecialStart`: when `accepted == true` and `SkillHealBonus.maxPerkActive == true`, set `superArmorByUser[userId] = { startAt = now, endAt = now + math.max(0.1, move.hitEndSec), dmgMult = 0.85 }`.

7. **`EnclosureGoldRate` (Lv.1–5) & `DummyMasteryRate` (Lv.1–5)**:
   - **`PenIdleRules.luau`**:
     - `PenIdleRules.calculateGoldPerSec(state, config, goldBonusMult?)`: multiply `total * penMult` by `safeMult(goldBonusMult, 1)` (`1.0 .. 1.50`).
     - `PenIdleRules.accrueGold(state, config, now, isOffline?, goldBonusMult?, offlineCapMult?)`:
       - When `isOffline == true`: cap `elapsed` at `math.max(0, config.offlineCapSeconds * safeMult(offlineCapMult, 1))` (`1.25` at Lv.5 -> `12h -> 15h`).
       - Forward `goldBonusMult` to `calculateGoldPerSec`.
   - **`MasteryRules.luau`**:
     - `MasteryRules.applyDummyHit(state, config, weaponType, hitCount?, masteryBonusMult?)`: `gain = dummyCfg.masteryPerHit * hits * safeMult(masteryBonusMult, 1)` (`1.0 .. 1.50`).
   - **`IdleSessionDomain.luau`**:
     ```luau
     export type IdleBonusOptions = {
     	goldBonusMult: number?,
     	offlineCapMult: number?,
     	masteryBonusMult: number?,
     }
     ```
     - Accept optional `bonuses: IdleBonusOptions?` on `onJoin`, `tick`, `hitDummy`, and `buildSnapshot` (so `snapshot.goldPerSec` and `snapshot.dummyMasteryPerSec` reflect equipped bonuses!).
   - **`DummyMasteryRate` Lv.5 Free Lobby Dummy Special**:
     - `CombatSessionDomain.startSpecial(state, data, attackSerial, freeSpecial: boolean?)`: when `freeSpecial == true`, accept without checking or deducting `combatGauge`, and set `nextState.specialPaidSerial = attackSerial` (so subsequent `validateAndResolveHit` hits see `specialAlreadyPaid == true` and deduct 0 gauge).
     - `CombatActionFSM`: when `config.freeSpecial == true`, allow `"Special"` input (idle or skill cancel) at 0 gauge without deducting `combatGauge`.
     - Server gate (`CombatRuntimeAdapter.onSpecialStart`): `freeSpecial` is `true` **ONLY** when ALL 4 hold:
       1. `combatCtx.stages.DummyMasteryRate.maxPerkActive == true`
       2. `dungeonAdapter().getPlayerFloor(player.UserId) == nil` (player is in 1F Lobby)
       3. `bridge ~= nil and bridge.pvpEnabled ~= true` (Lobby PVP Off)
       4. Player `HumanoidRootPart` is within `16` studs (horizontal or 3D `<= 16`) of their own `findOwnedPlot(userId)` -> `dummyPosition(plot)`.

### 4.2 Runtime Adapter & Client Wiring
- **`EquipmentRuntimeAdapter`**:
  - Expose `EquipmentRuntimeAdapter.resolveIdleBonuses(userId: number): IdleSessionDomain.IdleBonusOptions` (reads `stages.EnclosureGoldRate` and `stages.DummyMasteryRate` from `resolveCombatStats`).
  - Replicate player attributes whenever stats resolve or sync (`resolvePlayerCombat`, `fireResult`, `applyHumanoidHealth` / `sessionReady`):
    - `EquipDefense` (`number`)
    - `MoveSpeedMult` (`1 + stages.MoveSpeed.effectValue`)
    - `MoveSpeedNonCombatBonus` (`if stages.MoveSpeed.maxPerkActive then 0.10 else 0`)
    - `EvadeDistMult` (`1 + stages.EvadeDistance.effectValue`)
    - `EvadePostHasteActive` (`stages.EvadeDistance.maxPerkActive == true`)
    - `FocusChargeReduce` (`if activeWeapon == "DualBlades" then 0 else stages.Focus.effectValue`)
    - `DummyFreeSpecialActive` (`stages.DummyMasteryRate.maxPerkActive == true`)
- **`IdleLoopAdapter`**:
  - Use a lazy require helper (`loadEquipmentAdapter()`) to call `resolveIdleBonuses(userId)` (avoids circular require with `EquipmentRuntimeAdapter`).
  - Pass bonuses into `IdleSessionDomain.onJoin`, `tick`, `hitDummy`, and `buildSnapshot`.
- **`DungeonRuntimeAdapter`**:
  - Set `player:SetAttribute("ActiveDungeonFloor", floorNumber)` on dungeon entry and `0` on lobby return / player join.
  - Route boss hits (`applyBossImpactToPlayer` result + fallback) and field mob hits through `CombatRuntimeAdapter.applyIncomingDamageToPlayer(player, damage, { alreadyCheatResolved = ... })` (do NOT double-apply `CheatRuntimeAdapter.resolveTakenDamage`!).
- **`CombatRuntimeAdapter`**:
  - Expose `CombatRuntimeAdapter.applyIncomingDamageToPlayer(player: Player, rawDamage: number, options?: { alreadyCheatResolved: boolean? }): (number, number)` (returns `hpDamage, shieldAbsorbed`). Also route Lobby PVP defender damage (`onHitPlayer`) through it!
  - Track `lastCombatAt[userId]` on hits dealt (`HitBoss`, `HitMobs`, `HitPlayer`) and incoming damage taken; clear on `forgetPlayer` / death.
  - Replicate `InCombat` (`boolean`, `now - lastCombatAt <= 5.0`) and `TempShield` (`number`, `0` when expired/cleared) on `player`.
  - In `Heartbeat`: clear expired shields, update `InCombat` attribute, and step `CombatSessionDomain.stepEnergyRegen` (`+2/s`) for players with `EnergyGain.maxPerkActive == true` while `inCombat == true`, syncing `CombatGauge`.
- **`CombatController.client.luau`**:
  - Compute free-move `WalkSpeed` from fixed `BASE_WALK_SPEED = 16` (do NOT capture boosted `humanoid.WalkSpeed` back into `preferredWalkSpeed`):
    - `moveMult = finiteAttr("MoveSpeedMult", 1)`
    - `inLobbyNonCombat = (player:GetAttribute("ActiveDungeonFloor") or 0) == 0 and player:GetAttribute("LobbyPvpEnabled") ~= true and player:GetAttribute("InCombat") ~= true`
    - `nonCombatBonus = if inLobbyNonCombat then nonNegAttr("MoveSpeedNonCombatBonus", 0) else 0`
    - `hasteBonus = if os.clock() < evadeHasteUntil then 0.15 else 0`
    - `humanoid.WalkSpeed = 16 * (moveMult + nonCombatBonus + hasteBonus)`.
  - On FSM event `"DodgeEnded"`, if `player:GetAttribute("EvadePostHasteActive") == true`, set `evadeHasteUntil = os.clock() + 1.5`.
  - Sync `config.evadeDistanceMult`, `config.focusChargeReduce`, and `config.freeSpecial` (only true when `DummyFreeSpecialActive == true`, `ActiveDungeonFloor == 0`, `LobbyPvpEnabled ~= true`, and within `16` studs of own `TrainingDummy`), and apply `focusChargeReduce` (when `weaponType ~= "DualBlades"`) to the client charge bar goal.
  - **Wall Collision Guard**: during `Dodging`, before applying displacement `stepDist = stepped.displacement.Magnitude`, `Workspace:Raycast(root.Position, facing.Unit * (stepDist + 1.5), rayParams)` (excluding `character` and filtering out non-collidable parts via `CanCollide` check or `RespectCanCollide = true`), clamping `stepDist = math.max(0, hit.Distance - 1.5)` so players never clip into or stick on walls.

## 5. Acceptance Criteria (Automated Tests Only)
- [x] Unit tests verify:
  1. `DamageRules.spec.luau`: default `K = 100` unchanged AND explicit `defenseConstant = 250` matches `250 / (250 + defense)`.
  2. `CombatSessionDomain.spec.luau`:
     - `resolvePlayerIncomingDamage`: `Defense` `K=250` mitigation + Overheal Shield partial/full absorption + `8s` expiry.
     - `Focus` Lv.3 `+10%` damage on max-charge hit and on Overdrive-empowered hit (not on unempowered normal hit).
     - `EnergyGain` Lv.3 `stepEnergyRegen` (`+2/s` while `inCombat == true`, clamped to `gaugeMax`, `0` when `inCombat == false`).
     - `SkillHealBonus` Lv.1–3 scaled heal + Lv.3 `50%` overheal Shield capped at `25% MaxHP` with `8.0s` expiry.
     - `startSpecial(..., true)` allows `Special` at `0` gauge and sets `specialPaidSerial` so `validateAndResolveHit` succeeds with `0` gauge spent.
  3. `CombatActionFSM.spec.luau`:
     - `focusChargeReduce` shortens charge threshold for Greatsword (and does NOT shorten DualBlades).
     - `evadeDistanceMult` scales dodge displacement with fixed duration and emits `"DodgeEnded"`.
     - `freeSpecial = true` permits `Special` at `0` gauge without deducting gauge.
  4. `PenIdleRules.spec.luau` & `IdleSessionDomain.spec.luau`: `EnclosureGoldRate` Lv.1–5 `goldBonusMult` (`1.10..1.50`) + Lv.5 `offlineCapMult = 1.25` (`12h -> 15h`) + snapshot `goldPerSec`.
  5. `MasteryRules.spec.luau` & `IdleSessionDomain.spec.luau`: `DummyMasteryRate` Lv.1–5 `masteryBonusMult` (`1.10..1.50`) + snapshot `dummyMasteryPerSec`.
- [x] `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` exits 0.
- [x] Zero Roblox engine globals inside `Shared/Rules/` or `Server/Domain/`.

## 7. Completion Note
- **Date**: `2026-12-15`
- **Model**: `Grok 4.7 High`
- **verify.ps1**: `PASS 541/541 (70 files)` (`529 -> 541`, +12 cases in the six listed specs)
- Wired `Defense` (`K=250`), `Focus`, `MoveSpeed`, `EvadeDistance`, `EnergyGain`, `SkillHealBonus`, `EnclosureGoldRate`, and `DummyMasteryRate` through pure rules/domains and the combat, dungeon, and idle adapters. `IdleLoopAdapter` lazy-requires `EquipmentRuntimeAdapter`. Boss, field, and lobby PVP damage call `applyIncomingDamageToPlayer` with `alreadyCheatResolved = true` after the existing cheat resolve. Replicated `EquipDefense`, move/evade/focus attributes, `InCombat`, `TempShield`, and `ActiveDungeonFloor` for `TASK-073`.

## 6. Cursor Handoff Prompt (Copy & Paste)
> Select model: **`Grok 4.7 High`**
```text
Read docs/tasks/TASK-072.md and implement strictly within its Scope & Files and Data Contracts.
Do NOT modify anything listed under Out of Scope.
Be careful to lazy-require EquipmentRuntimeAdapter inside IdleLoopAdapter (to avoid circular require) and avoid double-applying CheatRuntimeAdapter.resolveTakenDamage when routing damage through CombatRuntimeAdapter.applyIncomingDamageToPlayer.
Run `powershell -ExecutionPolicy Bypass -File scripts/verify.ps1` until exit 0, update TASK-072.md (Status -> DONE + Completion Note) and Section 6 of docs/CURSOR_SOLO_PROTOCOL.md, and report changed files and test summary concisely.
```
