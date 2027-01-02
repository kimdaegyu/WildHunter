# WildHunter — Excel Data Sheet Schema (`DATA_SCHEMA.md`)

All gameplay balance and content tables live in `src/ReplicatedStorage/Shared/Table/*.xlsx`.
After editing any `.xlsx` file, run:

```powershell
powershell -ExecutionPolicy Bypass -File scripts/sync-content.ps1
```

## Global Sheet Conventions
1. **Worksheet**: Always use the **first worksheet**; Row 1 = unique non-empty column headers.
2. **Primary Key**: Positive integer `Id` column (unique, ascending) whenever referenced by atlases or foreign keys.
3. **Localization Columns**: Name any localization key column with the `Key` suffix (`NameKey`, `DescKey`, `TitleKey`) so `scripts/sync_localization.py` auto-discovers missing keys into `src/localization/WildHunter.csv`. *(Exception: `SoundKey` in `SoundDataSheet.xlsx` is an internal audio cue ID, explicitly excluded via `NON_LOCALIZATION_KEY_COLUMNS` in `scripts/sync_localization.py`.)*
4. **Big Numbers**: Store numeric values as standard Excel numbers (or scientific notation like `1e18`); `sync_tables.py` serializes them cleanly into UTF-8 `.txt` StringValues.
5. **List Fields**: Use semicolon-delimited strings for compact lists (e.g. `101:5;102:2` for `ItemId:Count` recipes) and parse them in pure Luau loaders under `src/ReplicatedStorage/Shared/Config/`.

---

## Sheet Catalog (19 Core Tables)

### 0. `GradeDataSheet.xlsx` (Unified 5-Grade Master)
Shared by **Tamed Pen Beasts**, **Capture Cages**, **Weapons**, **Armor (8 Parts)**, and **Accessories (5 Slots)**.

| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `1` .. `5` | `1=Common`, `2=Rare`, `3=Epic`, `4=Legendary`, `5=Mythic` |
| `Code` | string | `Mythic` | Stable internal code |
| `NameKey` | locKey | `Grade.Mythic.Name` | Localization key (`en-us` + `ko`) |
| `ColorHex` | string | `#FF3B5C` | UI frame / aura tint |
| `PenGoldMult` | number | `12.0` | Multiplier on tamed beast `PenGoldPerSec` in Pen |
| `EquipStatMult` | number | `2.5` | Multiplier on Weapon / Armor / Accessory stats |
| `DefaultRollWeight` | number | `1` | Fallback probability weight when a sheet omits custom grade weights |

---

### 1. `ConstDataSheet.xlsx` (Global Tuning Constants)
| Column | Type | Example | Notes |
|---|---|---|---|
| `Key` | string | `LobbyMaxPlayers` | Unique constant key |
| `Value` | string/number | `12` | Parsed by typed getter |
| `Type` | enum | `number` / `string` / `boolean` | Validation type |
| `Desc` | string | `Max players in 1F Lobby` | Designer note |

*Initial required keys*: `LobbyMaxPlayers=12`, `LobbyPlotCenterDist=130`, `LobbyPlotSideLength=50`, `LobbyPlotDummyOffset=34`, `DungeonMaxPlayers=4`, `DungeonSizeStuds=500`, `DungeonFloorCount=15`, `HpScaleDownDelaySec=10`, `OfflineGoldCapHours=12`, `BigNumberMaxCap=1e250`, `InputBufferWindowSec=0.2`, `SoftAimMaxAngleDeg=30`, `SoftAimMaxDist=18`, `BaseCritMultiplier=1.5`, `BaseDodgeCooldownSec=1.2`, `DodgeIFrameStartSec=0.05`, `DodgeIFrameEndSec=0.32`, `DodgeDurationSec=0.45`, `DodgeMoveDist=11`.

*V1 Production keys (Phase 0+ — add to `ConstDataSheet.xlsx` when Phase 1/2 tasks land)*:
- **Training Dummy Auto-Train**: `DummyAutoRadiusStuds=6`, `DummyExitOffsetRightStuds=8`, `DummyAutoAttackIntervalSec=0.85`
- **Capture Cage Carry & Inventory**: `CageCarryAutoReturnDelaySec=2.5`, `CageInventoryMaxSlots=20`
- **Lobby Drop Broadcast**: `LobbyDropBroadcastMinGrade=4` *(4 = Legendary, 5 = Mythic)*
- **Dismantle (분해) Refund Ratios**: `MonsterDismantleGoldSec=120` *(refunds `PenGoldPerSec × Grade.PenGoldMult × 120` Gold)*, `EquipDismantleGoldRatio=0.35`, `EquipDismantleMatRatio=0.50`, `AccessoryDismantleBaseGold=250` *(scaled by `Grade.EquipStatMult` and floor tier)*
- **Combat Prefab Folder Mode & Swarm Stress Test (Phase 4.7)**:
  - `UseTempCombatPrefabs=false` *(boolean; `false` uses official `ServerStorage/Prefabs/{StageN, UserWeapon, MonsterWeapon}` hierarchy; `true` legacy Temp fallback only)*
  - `TempSwarmTestCount=0` *(number; `0` = use `DungeonDataSheet.MobPool` normally; `1..150` = override B1F swarm count for Studio 100+ mob performance testing with mixed melee + projectile mobs)*
- **Hack-and-Slash Full-Combo, Field Tempo & Special Lifesteal (TASK-059..065)**:
  - `FieldKillSkillCooldownReduceSec=0.5` *(seconds shaved off remaining `Skill1` & `Skill2` cooldowns per field normal mob kill; never triggers in Boss Arena)*
  - `FieldMobHitstopSec=0.025` *(short crisp hitstop cap for field normal mob hits so wide AoE cleaves keep momentum while Boss hits retain full `WeaponMoveDataSheet.HitstopSec`)*
  - `FieldCleaveMaxTargetsWide=16` *(max simultaneous field mob targets hit by wide AoE slots `Skill2` and `Special`; normal swings remain `8`)*
  - `LifestealMaxHealPctOfMaxHp=0.3` *(max fraction of attacker's `MaxHealth` healed across a single `Special` activation; per-tick cap is `(MaxHealth * LifestealMaxHealPctOfMaxHp) / HitCount`)*
- **Diablo 14-Slot Hybrid 11-Stat Loot & Inventory Tuning (TASK-068..073)**:
  - `BaseCritRate=0.05` *(hunter innate crit probability before equipment)*
  - `CritRateCap=0.80` *(hard cap on final CritRate; `BaseCritMultiplier=1.5` remains fixed)*
  - `DefenseConstantK=250` *(diminishing-return defense constant: `DmgMult = K / (K + Defense)`)*
  - `EquipInventoryMaxTotal=200` *(total stored weapons + armors + accessories cap to protect DataStore size during Diablo farming)*
  - `OverhealShieldRatio=0.50`, `OverhealShieldMaxPctOfMaxHp=0.25`, `OverhealShieldDurationSec=8` *(`SkillHealBonus` Lv.3 MAX perk temporary shield)*
  - `EvadePostSpeedBonus=0.15`, `EvadePostSpeedDurationSec=1.5` *(`EvadeDistance` Lv.3 MAX perk post-roll haste)*
  - `EnergyPassivePerSec=2.0`, `CombatStateTimeoutSec=5.0` *(`EnergyGain` Lv.3 MAX perk in-combat energy regen)*
  - `FieldMobEquipDropChance=0.12`, `BossEquipDropCount=2` *(Diablo field & boss gear drop pacing)*
- **3-Lane Dungeon, On-Demand Pack Spawn, Clear Countdown & Buff Shrine (TASK-075..079)**:
  - `MobPackTriggerRadiusStuds=95` *(distance from pack anchor at which a `Pending` mob pack materializes into active mobs)*
  - `MobPackSleepRadiusStuds=165` *(distance past which idle, non-aggroed active packs enter `Sleeping` to skip AI & motion replication)*
  - `BossClearReturnDelaySec=10` *(countdown seconds after Boss kill before all hunters in the dungeon instance return to 1F Lobby — unifies cage-carry return)*
  - `EliteEquipDropCount=1` *(guaranteed Diablo equipment drops rolled when killing an `IsElite = TRUE` field monster)*
  - `BuffShrineDurationSec=60`, `BuffShrineAtkBonus=0.25`, `BuffShrineMoveSpeedBonus=0.20` *(Right-lane shrine grants +25% Attack and +20% MoveSpeed until clear or departure. BuffShrineDurationSec remains for legacy loaders and has no effect on duration.)*
- **Boss Revive System & 3-Minute Encounter Timer (TASK-235..236)**:
  - `BossReviveCooldownSec=10` *(countdown seconds after lethal hit in B1F–B15F Boss Arena before `Revive in Dungeon` button activates)*
  - `BossFreeReviveMaxCount=2` *(free in-dungeon revives per player per boss encounter; Monthly Boost grants unlimited)*
  - `BossReviveInvulnSec=3` *(invulnerability seconds granted immediately after reviving inside the Boss Arena)*
  - `BossReviveDecisionTimeoutSec=30` *(seconds after revive cooldown expires before an AFK downed player is automatically moved to `Revive Outside`)*
  - `BossTimeLimitSec=180` *(3-minute encounter time limit starting when the boss acquires its first aggro target after intro freeze)*
  - `BossTimeWarnThresholdSec=10` *(remaining seconds threshold at which the boss timer turns red and plays `BossTimerWarn` SFX each second)*

---

### 2. `ItemDataSheet.xlsx` *(Seeded — Atlas: `ItemIcons`)*
| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `1` | Maps 1:1 to `assets/atlases/ItemIcons/source/{Id}.png` |
| `Code` | string | `GOLD` | Stable internal code |
| `NameKey` | locKey | `Item.Gold.Name` | Auto-synced to `WildHunter.csv` |
| `DescKey` | locKey | `Item.Gold.Desc` | Optional description key |
| `Category` | enum | `Currency` / `Material` / `Egg` / `Consumable` | Inventory tab (`Egg` = Capture Cage internal category) |
| `GradeId` | int (FK) | `1` .. `5` | Links to `GradeDataSheet.Id` |

---

### 3. `WeaponDataSheet.xlsx` (4 Weapon-Class Combat Archetype Definitions)
Stores the **4 weapon-class representative combat specs** (`Greatsword`, `Hammer`, `DualBlades`, `Staff` — 1 row per class) consumed by `CombatTableLoader` (`GaugeMax`, `FullChargeBuffMult/Sec/Vfx`, fallback `ModelAssetId`). Individual equippable/craftable/droppable weapons live in **`WeaponItemDataSheet.xlsx`** (§3.1).

| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `1001` | Class archetype ID (`1001..1004`) |
| `WeaponType` | enum | `Greatsword` / `Hammer` / `DualBlades` / `Staff` | Unique weapon class key (1 row per class) |
| `NameKey` | locKey | `Weapon.IronGreatsword.Name` | Localization key |
| `Tier` | int | `1` | Baseline class tier |
| `CraftGradeWeights` | list | `1:50;2:30;3:14;4:5;5:1` | Legacy/fallback grade weights |
| `BaseDamage` | number | `48` | Class combat fallback base damage |
| `BaseCriRate` | number | `0.08` | Class combat fallback crit |
| `GaugeMax` | number | `100` | Combat Gauge cap |
| `CraftHunterLv` / `CraftGold` / `CraftMats` | — | — | Legacy fields retained for `CombatTableLoader` backwards compatibility |
| `ModelAssetId` | string | `Weapon_Greatsword_01` | Fallback prefab in `ServerStorage.Prefabs.UserWeapon` |
| `FullChargeBuffMult` | number | `1.5` | Damage multiplier applied to subsequent hits after landing a Max-Charge hit (`1.0` = disabled) |
| `FullChargeBuffSec` | number | `4.5` | Duration in seconds of the Full-Charge empower buff (`0` = disabled) |
| `FullChargeBuffVfx` | string | `VFX_Buff_Overdrive_Greatsword` | Character body aura VFX identifier while Full-Charge buff is active (`""` = none) |

---

### 3.1 `WeaponItemDataSheet.xlsx` (Equippable Weapon Item Catalog — `TASK-105`, Atlas: `EquipIcons`)
Master catalog for **all individual weapon items** (multiple tiers/variants per `WeaponType`), aligned strictly with `docs/Equipment_Slot_Stat_Matrix.xlsx` (1 Fixed stat `AttackPower` + 0..3 random affixes by Grade):

| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `1000` / `1001` / `1101` | Unique Weapon Item ID (maps 1:1 to `EquipIcons` atlas) |
| `WeaponType` | enum | `Greatsword` / `Hammer` / `DualBlades` / `Staff` | Links to `WeaponDataSheet` & `WeaponMoveDataSheet` for moveset/mastery |
| `NameKey` | locKey | `WeaponItem.StarterGreatsword.Name` | Auto-synced to `WildHunter.csv` |
| `Tier` | int | `1` / `2` | Progression tier (scales random affix ranges) |
| `BaseAttackPower` | number | `18` / `48` / `82` | Fixed stat `AttackPower` base at Grade 1 (scaled by `Grade.EquipStatMult`) |
| `CraftGradeWeights` | list | `1:50;2:30;3:14;4:5;5:1` | `GradeId:Weight` rolled on craft (`1:100` for Starter `1000`) |
| `CraftHunterLv` | int | `1` | Required Hunter Level for target crafting |
| `CraftGold` | number | `250` | Target crafting Gold cost (`0` for Starter) |
| `CraftMats` | list | `101:4;102:2` | `ItemId:Count` semicolon list (`""` for Starter) |
| `ModelAssetId` | string | `Weapon_Greatsword_01` | 3D prefab in `ServerStorage.Prefabs.UserWeapon` |
| `IsStarter` | boolean | `TRUE` / `FALSE` | `TRUE` (`Id=1000` Novice Greatsword): granted in inventory & equipped on account creation |
| `CanDrop` | boolean | `TRUE` / `FALSE` | `FALSE` excludes item from field/boss drop pools (Starter `1000` = `FALSE`) |
| `CanCraft` | boolean | `TRUE` / `FALSE` | `FALSE` excludes item from Forge crafting list (Starter `1000` = `FALSE`) |

---

### 4. `WeaponMoveDataSheet.xlsx` (MHW-Precision Combos, Charges, Hitstop, Impacts & Special Lifesteal)
| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `10101` | Move ID *(33 active rows across 4 weapons; legacy Greatsword Tackle `Id=10110` removed in `TASK-064`)* |
| `WeaponType` | enum | `Greatsword` | Weapon class |
| `MoveSlot` | enum | `Normal1` / `Normal2` / `Normal3` / `Charge1` / `Charge2` / `Charge3` / `Special` / `Skill1` / `Skill2` | Action binding (`Charge3` = Greatsword True Charged Slash; `Tackle` removed in `TASK-064` and ignored if present) |
| `MotionValue` | number | `1.35` | Damage multiplier |
| `StunDamage` | number | `15` | Flat/scaled Stun accumulation |
| `KnockdownDamage` | number | `20` | Knockdown accumulation |
| `PartBreakMult` | number | `1.2` | Multiplier to PartBreakDamage |
| `GaugeDelta` | number | `12` / `-100` | `+` builds Combat Gauge on the first **confirmed hit** of the attack (never on whiff); `-` is consumed the moment the move is used (`Special`, hit or whiff) |
| `ChargeSec` | number | `0.8` | `0` for non-charge moves (sweet-spot full charge time) |
| `CooldownSec` | number | `6.0` | Cooldown for Skill1/Skill2 |
| `AttackMoveDist` | number | `6.5` | Studs moved forward during swing (Attack Movement) |
| `HitStartSec` | number | `0.25` | Pure-data mirror of `HitStart` Keyframe Marker |
| `HitEndSec` | number | `0.42` | Mirror of `HitEnd` |
| `ComboWindowSec` | number | `0.48` | Mirror of `ComboWindow` |
| `DodgeCancelSec` | number | `0.55` | Mirror of `DodgeCancel` |
| `RecoveryEndSec` | number | `0.78` | Full recovery duration |
| `AnimClipName` | string | `Player_Greatsword_Attack_01` | Matches `docs/ASSET_SPEC.md` |

*MHW Precision Combat Extension Columns (Phase 3 — optional defaults if omitted in legacy rows)*:

| Column | Type | Example | Default | Notes |
|---|---|---|---|---|
| `ChargeLevel` | int | `0` .. `3` | `0` | Charge stage (`1=Charged`, `2=Strong Charged`, `3=True Charged`) |
| `OverchargeSec` | number | `0.45` | `0` | Extra hold seconds past sweet spot before overcharge penalty triggers |
| `OverchargeMult` | number | `0.80` | `1.0` | Damage multiplier if player overcharges instead of releasing on flash |
| `MoveStartSec` | number | `0.10` | `0` | Start time of forward lunge (`AttackMoveDist`) synced to animation |
| `MoveEndSec` | number | `0.36` | `HitEndSec` | End time of forward lunge |
| `HitboxShape` | enum | `Arc` / `Box` / `Line` / `Sphere` | `Arc` | Authoritative server hitbox volume shape |
| `HitboxRange` | number | `11.5` | `10` | Forward reach in studs |
| `HitboxWidthDeg` | number | `110` | `90` | Cone angle (deg) for `Arc` or width (studs) for `Box`/`Line` |
| `HitCount` | int | `3` | `1` | Multi-hit count per attack sequence (e.g., 3-hit advancing whirlwind every `0.333s`, DualBlades flurries, True Charged Slash). Each tick (`hitIndex = 1..HitCount`) re-evaluates overlapped boss part at live position (`attackSerial` validated on server; 1 part per tick) |
| `SuperArmorStartSec` | number | `0.05` | `0` | Window start granting immunity to `Hitstun`/`Launch`/`Knockdown` (retained for future hyper-armor moves) |
| `SuperArmorEndSec` | number | `0.42` | `0` | Window end for super-armor |
| `SuperArmorDmgMult` | number | `0.50` | `1.0` | Incoming damage multiplier while in super-armor (`0.5` = 50% dmg taken) |
| `HitstopSec` | number | `0.09` | `0.03` | Attacker/target hit-freeze duration on connect (amplified on weak point) |
| `CameraShakePreset` | enum | `None` / `Light` / `Medium` / `Heavy` / `Ultra` | `Light` | Mapped to `CameraShakeDriver` |
| `ImpactType` | enum | `Light` / `Heavy` / `Launch` / `Knockdown` | `Light` | Reaction inflicted on field mobs / PVP targets |
| `KnockbackDist` | number | `8.0` | `0` | Horizontal knockback studs inflicted on non-super-armored targets |
| `LaunchHeight` | number | `4.5` | `0` | Vertical launch height studs on `Launch` impact |
| `CancelToSlots` | list | `Dodge;Skill1;Skill2;Special` | `Dodge` | Semicolon-delimited valid cancel targets. `Dodge` opens unconditionally at `DodgeCancelSec`. `Skill1` / `Skill2` / `Special` open at `HitEndSec` using the **Hybrid Hit-Confirm rule (`TASK-067`)**: unconditional on `Skill1` (gap-closer exception), and **hit-confirmed only** on `Normal3`, max-charge (`Charge3`/`Charge2`), `Skill2`, and `Special` |
| `LifestealPct` | number | `0.1` | `0` | Fraction (`0..1`) healed on accepted, non-evaded `Special` hits (`0.1` on all 4 weapons' `Special` rows, `0` on others). Based on **actual HP lost** (`sum(min(remainingHp, incomingDamage)) * LifestealPct`; overkill excluded; Boss/PVP use actual HP drop; Training Dummy uses resolved swing damage), capped per tick by `MaxHealth * LifestealMaxHealPctOfMaxHp / HitCount` and `MaxHealth - Health` (`TASK-064..065`) |

---

### 5. `SkillTreeDataSheet.xlsx` (7-Hub 18-Node Constellation Skill Tree — Hunter Level Revamp)
- **Zero Prerequisites**: `PrereqNodeId = 0` for all 18 nodes; progression gates solely on `UnlockHunterLv` (`1 / 5 / 10 / 15 / 35 / 50 / 75`).
- **Auto-Unlocked Active Skills**: `Skill 1 (E)` auto-unlocks at **Hunter Lv 5**, and `Skill 2 (R)` auto-unlocks at **Hunter Lv 10**.
- **Point Economy**: All 18 nodes have `MaxRank = 10` (`180` total ranks across 7 hubs) vs `99` total Skill Points at max Hunter Level `99` (`Lv 1` starts with `1` SP, `+1` SP per level `2..99`).
- **Option B Stat Formula**: `BaseDamagePct` (`Attack Mastery I/II`) and `BaseHPPct` (`Vitality Mastery I/II`) scale combined `(HunterBase + GearFlat)` additively (`1 + SetPct + SkillPct`).
- **Endgame Hubs (`Tier 6: Lv.50` & `Tier 7: Lv.75`)**:
  - `Tier 6 (Lv.50)`: `SpecialDamagePct` (`+0.05/rk`), `KnockdownPct` (`+0.05/rk`), `OverdriveDurationPct` (`+0.05/rk`).
  - `Tier 7 (Lv.75)`: `BossDamagePct` (`+0.03/rk`), `CritDamageAdd` (`+0.03/rk`, added to `BaseCritMultiplier`).

| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `13` | Stable Node ID (`2..4, 6..11, 13..21`) |
| `WeaponType` | enum | `All` *(primary)* / `Greatsword` / `Hammer` / `DualBlades` / `Staff` | Default `All` so hunters freely swap weapons without losing investments |
| `NameKey` | locKey | `SkillTree.BaseDamage1.Name` | Localization key (`en-us` + `ko`) |
| `StatType` | enum | `BaseDamagePct` / `BaseHPPct` / `Skill1DamagePct` / `Skill1MoveDistPct` / `Skill1CooldownReducePct` / `Skill2DamagePct` / `Skill2RangePct` / `Skill2CooldownReducePct` / `DodgeCooldownReducePct` / `PartBreakPct` / `StunPct` / `SpecialDamagePct` / `KnockdownPct` / `OverdriveDurationPct` / `BossDamagePct` / `CritDamageAdd` | Drives `SkillTreeRules.computeModifiers` |
| `ValuePerRank` | number | `0.01` / `0.025` / `0.05` / `0.03` | Additive effect per rank |
| `MaxRank` | int | `10` | Max node rank (`10` across all 18 nodes = `180` total ranks) |
| `PrereqNodeId` | int | `0` | `0` for all nodes (no cross-node prerequisite chains) |
| `UnlockHunterLv` | int | `1` / `5` / `10` / `15` / `35` / `50` / `75` | Level hub unlock threshold |
| `CostType` | enum | `SkillPoint` / `Gold` | Upgrade currency (`SkillPoint` for all 18 nodes) |
| `BaseCost` | number | `1` | Rank 1 cost |
| `CostGrowth` | number | `1` | Cost multiplier per rank |
| `Tier` | int | `1` .. `7` | Level Hub group (`1=Lv1`, `2=Lv5`, `3=Lv10`, `4=Lv15`, `5=Lv35`, `6=Lv50`, `7=Lv75`) |
| `NodeShape` | enum | `Circle` / `Square` / `Diamond` | Visual frame shape |
| `PosX` | number | `0.07` .. `0.93` | Normalized X (`0..1`) on the 7-hub constellation board (or horizontal scroll canvas) |
| `PosY` | number | `0.22` / `0.78` | Normalized Y (`0..1`) on the constellation board (central spine at `Y = 0.50`) |
| `IconId` | int | `9035` | Atlas icon ID |

---

### 6. `ArmorPartDataSheet.xlsx` (8 Parts — Fixed `MaxHP` Only, `TASK-068..069`, `TASK-105`)
Aligned strictly with `docs/Equipment_Slot_Stat_Matrix.xlsx`: all 8 armor parts carry **1 Fixed stat (`MaxHP`)** via `BaseMaxHP` and roll `Defense` + 2 combat staged stats from the random pool (legacy `BonusDefense` / `BonusDamage` / `BonusCriRate` columns removed).

| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `2001` | Part ID (maps 1:1 to `EquipIcons` atlas) |
| `Slot` | enum | `Head` / `Shoulder` / `Torso` / `Bracers` / `Hands` / `Belt` / `Legs` / `Feet` | Exact 8 armor parts |
| `SetId` | int (FK) | `1` | Links to `ArmorSetDataSheet.Id` |
| `NameKey` | locKey | `Armor.BoneHead.Name` | Localization key |
| `Tier` | int | `1` | Progression tier (scales random affix ranges) |
| `UnlockHunterLv` | int | `3` | Hunter Level required for target crafting |
| `CraftGradeWeights` | list | `1:50;2:30;3:14;4:5;5:1` | `GradeId:Weight` rolled on target craft / drop |
| `BaseMaxHP` | number | `90` | Fixed stat `MaxHP` base at Grade 1 (scaled by `Grade.EquipStatMult`) |
| `CraftGold` | number | `220` | Target crafting Gold cost |
| `CraftMats` | list | `101:3;102:1` | `ItemId:Count` (materials refunded by Dismantle) |

---

### 7. `ArmorSetDataSheet.xlsx` (2-Set & 4-Set Bonuses — Retained)
| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `1` | Set ID |
| `NameKey` | locKey | `ArmorSet.BoneHunter.Name` | Localization key |
| `Set2Stat` | enum | `DamagePct` / `HPPct` / `CriRateAdd` / `PartBreakPct` / `StunPct` | 2-piece bonus stat |
| `Set2Value` | number | `0.15` | 2-piece bonus magnitude |
| `Set4Stat` | enum | `DamagePct` / `DodgeCooldownReducePct` / `PartBreakPct` / `StunPct` | 4-piece bonus stat |
| `Set4Value` | number | `0.35` | 4-piece bonus magnitude |

---

### 8. `AccessoryDataSheet.xlsx` (4 Drop Slots Fixed `AttackPower` + BM-Exclusive Charm — `TASK-102`, `TASK-105`)
Aligned strictly with `docs/Equipment_Slot_Stat_Matrix.xlsx`: legacy `DamageMin..CriRateMax` range columns removed; droppable accessories carry **1 Fixed stat (`AttackPower`)** via `BaseAttackPower` and roll `CritRate` / `EnclosureGoldRate` / `DummyMasteryRate` by Grade.

| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `3001` | Accessory template ID (maps 1:1 to `EquipIcons` atlas) |
| `Slot` | enum | `Necklace` / `Earring` / `Ring` / `Charm` | `Ring` fits `RingL`/`RingR`; `Necklace`/`Earring`/`Ring` drop with fixed `AttackPower`; `Charm` is **BM/Shop-exclusive** (`GradeId = 4` Legendary fixed, fixed `EnclosureGoldRate +1` / `DummyMasteryRate +1` / `MythicDropDouble +1`, 0 random) |
| `NameKey` | locKey | `Acc.WyvernRing.Name` | Localization key |
| `Tier` | int | `1` | Progression tier for random affix scaling |
| `BaseAttackPower` | number | `20` / `0` | Fixed stat `AttackPower` base at Grade 1 (`0` for `Charm`) |
| `GradeWeights` | list | `1:40;2:30;3:18;4:9;5:3` | `GradeId:Weight` rolled on drop (`4:100` for `Charm`) |
| `SourceBossId` | int (FK) | `101` / `0` | Links to `MonsterDataSheet.Id` (`0` for `IsShopOnly = TRUE` Charm rows) |
| `DropWeight` | number | `24` / `0` | Relative drop weight among boss's accessory pool (`0` for `IsShopOnly = TRUE` Charm rows — never drops) |
| `IsShopOnly` | boolean | `FALSE` / `TRUE` | `TRUE` excludes template from all field/boss drop pools (`3007`..`3008`) |
| `VfxEffectId` | string | `VFX_Charm_AshAura` | Cosmetic body aura VFX identifier granted while equipping BM `Charm` (`""` for standard accessories) |

---

### 9. `MonsterDataSheet.xlsx` *(Atlas: `MonsterIcons`)*
| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `1` | Maps 1:1 to `assets/atlases/MonsterIcons/source/{Id}.png` |
| `NameKey` | locKey | `Monster.AshFang.Name` | Localization key |
| `IsBoss` | bool | `FALSE` / `TRUE` | Field mob vs Boss |
| `BaseHP` | number | `500` | 1-player base HP |
| `BaseDamage` | number | `18` | Base attack damage |
| `HunterExp` | number | `25` | EXP awarded on kill |
| `GoldDrop` | number | `40` | Direct Gold awarded on kill *(V1 Balance column; default `0` if omitted in legacy rows)* |
| `StunThreshold` | number | `120` | `0` if immune (bosses > 0) |
| `StunDurationSec` | number | `5.5` | Crouched groggy Stun pose duration in seconds *(default `5.0`)* |
| `KnockdownThreshold` | number | `180` | Knockdown accumulation threshold |
| `KnockdownDurationSec` | number | `7.0` | Floor-toppled Knockdown pose duration in seconds *(default `6.5`)* |
| `EnrageHpRatio` | number | `0.40` | HP ratio threshold (`0..1`) triggering Boss Enrage *(0 = disabled)* |
| `EnrageSpeedMult` | number | `1.15` | Animation & pattern tempo multiplier while enraged *(default `1.0`)* |
| `EnrageDamageMult` | number | `1.20` | Damage multiplier while enraged *(default `1.0`)* |
| `HeadHitHeightStuds` | number | `5.0` | Target head height above ground in hunched combat stance (`3.5–6.5` studs for R15 ground strikes) |
| `PenGoldPerSec` | number | `15` | Passive Gold/sec when tamed & placed in Pen |
| `EggDropId` | int (FK) | `501` | Optional Capture Cage `EggDataSheet.Id` |
| `EggDropChance` | number | `0.08` | Capture Cage drop probability (`0.0`–`1.0`) |
| `MatDrops` | list | `101:1-2:0.8;102:1:0.25` | `ItemId:Min-Max:Chance` |
| `PrefabName` | string | `Stage1/Boss` / `Stage1/Normal1` | Path under `ServerStorage.Prefabs` (`Stage<N>/Boss`, `Stage<N>/Normal1..N`) |

*Lightweight R15 Field Mob Combat Extension Columns (Phase 4.7 — optional defaults if omitted in legacy rows)*:

| Column | Type | Example | Default | Notes |
|---|---|---|---|---|
| `MobWeaponId` | int (FK) | `1` | `0` | Links to `MobWeaponDataSheet.Id` (`0` = unarmed melee fallback) |
| `MoveSpeed` | number | `11.0` | `11.0` | Field chase/return move speed in studs/sec |
| `AttackSpeedMult` | number | `1.0` | `1.0` | Per-monster attack speed multiplier (`effectiveCooldown = weapon.AttackCooldownSec / AttackSpeedMult`, `effectiveDuration = weapon.AttackDurationSec / AttackSpeedMult`, `effectiveHitTiming = weapon.HitTimingSec / AttackSpeedMult`) |
| `AggroRadius` | number | `55` / `48` | `55` (mob) / `48` (boss) | Aggro detection radius in studs (for Bosses, entering this radius or landing a first strike inside the Boss Arena triggers aggro and seals all 3 arena doorways) |
| `IsElite` | boolean | `TRUE` | `FALSE` | Marks Left-lane Elite field monsters (`Id=11..13`, 1.35× client visual scale, gold `★` nameplate, guaranteed `EliteEquipDropCount` gear drop) |
| `IdleAnimClip` | string | `Mob_R15_Idle` | `""` | Explicit R15 Idle animation clip (blank -> prefab/shared fallback) |
| `MoveAnimClip` | string | `Mob_R15_Move` | `""` | Explicit R15 Move animation clip (blank -> prefab/shared fallback) |
| `AttackAnimClip` | string | `""` | `""` | Optional per-monster R15 Attack clip override (blank -> `MobWeaponDataSheet.AttackAnimClip` -> shared fallback) |

---

### 10. `BossPartDataSheet.xlsx` (Boss Tail-Only Part Break)
Bosses use the `HumanoidRigDescription` single-skinned-mesh rig (`docs/ASSET_SPEC.md`). **Part Break exists ONLY for `Tail`** (`Head` and `Back` part breaks and their restraint-seal VFX `HeadCrown` / `BackChains` are removed). Hitting the boss body (`partId = nil`) deals `1.0x` damage and accumulates Stun/Knockdown normally; hitting `Tail` (`Boss1.tripo_node_d4306e76.Tail`) accumulates Tail break damage until the tail physically severs, drops, fades out, and grants bonus break rewards to all encounter participants.

| Column | Type | Example | Default | Notes |
|---|---|---|---|---|
| `Id` | int (PK) | `1` | — | Row ID |
| `MonsterId` | int (FK) | `101` | — | Boss `MonsterDataSheet.Id` |
| `BreakPartId` | string | `Tail` | — | Matches Model Attribute `BreakPartId` (or fallback part name `Tail` on `HumanoidRigDescription` rigs) |
| `HitZone` | enum | `Weak` / `Normal` / `Armored` | — | Hit feedback category before break (`Tail` = `Normal`) |
| `HitZoneMult` | number | `1.1` | — | Damage multiplier while unbroken |
| `BreakThresholdRatio` | number | `0.25` | `0` | Fraction of Boss BaseHP to sever the Tail |
| `BreakRewardItemId` | int (FK) | `102` | `0` | Guaranteed bonus drop item ID on break (awarded to all active encounter participants) |
| `BreakRewardCount` | int | `2` | `0` | Bonus drop count on break |
| `BrokenHitZoneMult` | number | `1.1` | `HitZoneMult` | Damage multiplier after break |
| `StunMult` | number? | *(blank)* | `nil` | Leave blank for Tail-only bosses so body hits (`partId = nil`) continue accumulating Stun normally |
| `KnockdownMult` | number? | *(blank)* | `nil` | Leave blank for Tail-only bosses so body hits (`partId = nil`) continue accumulating Knockdown normally |
| `PartBreakFlinchSec` | number | `2.5` | `1.6` | Heavy stagger (`PartBreak` phase) duration triggered immediately on Tail sever |
| `BreakFxStyle` | enum | `TailShackle` / `None` | `None` | Optional Tail VFX preset (`HeadCrown` and `BackChains` are removed) |
| `BreakRewardDrops` | list | `102:2-2:1.0` | `""` | Optional multi/probabilistic `ItemId:Min-Max:Chance` bonus drops rolled for all encounter participants on break |

---

### 11. `BossPatternDataSheet.xlsx` (MHW-Precision Boss Patterns, Lunges & Player Impacts)
| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `1` | Pattern ID |
| `MonsterId` | int (FK) | `101` | Boss ID |
| `PatternCode` | string | `TailSweep` | Pattern identifier |
| `Weight` | number | `30` | Selection weight |
| `MinRange` | number | `0` | Activation min distance (studs) |
| `MaxRange` | number | `22` | Activation max distance |
| `TelegraphSec` | number | `0.65` | Warning window (>= 0.45s for heavy attacks) |
| `HitStartSec` | number | `0.65` | Active hitbox start |
| `HitEndSec` | number | `0.90` | Active hitbox end |
| `RecoveryEndSec` | number | `1.55` | Total clip duration |
| `DamageMult` | number | `1.8` | Multiplies Boss `BaseDamage` |
| `TargetThreatWeight` | number | `1.5` | Weight for recent-damage threat in Weighted Random Target Selection |
| `TargetDistWeight` | number | `1.0` | Weight for proximity in Weighted Random Target Selection |
| `AnimClipName` | string | `Boss_AshWyvern_TailSweep_01` | Matches `docs/ASSET_SPEC.md` |

*MHW Precision Boss Pattern Extension Columns (Phase 3 — optional defaults if omitted in legacy rows)*:

| Column | Type | Example | Default | Notes |
|---|---|---|---|---|
| `PatternCategory` | enum | `Melee` / `Charge` / `LeapSlam` / `AoE` / `Roar` / `Combo` | `Melee` | Controls AI variety & anti-spam cooldown grouping |
| `MoveDist` | number | `28.0` | `0` | Forward charge/lunge distance in studs (`0` = stationary swing) |
| `MoveStartSec` | number | `0.55` | `HitStartSec` | Timestamp when boss lunge motion begins |
| `MoveEndSec` | number | `1.05` | `HitEndSec` | Timestamp when boss lunge motion stops |
| `TrackStopSec` | number | `0.45` | `TelegraphSec` | Timestamp when boss locks facing direction (allows player dodge/side-step) |
| `TelegraphShape` | enum | `Circle` / `Cone` / `Line` / `Ring` | `Cone` | Ground danger VFX & server hitbox geometry |
| `HitboxRange` | number | `22.0` | `MaxRange` | Active hitbox reach (studs) |
| `HitboxWidth` | number | `14.0` | `10.0` | Width in studs (`Line`/`Box`) or angle in deg (`Cone`) |
| `ImpactType` | enum | `Flinch` / `Knockback` / `Launch` / `Knockdown` / `RoarStun` | `Knockback` | Hit reaction inflicted on players (heavy slams/charges -> `Launch` or `Knockdown`) |
| `KnockbackDist` | number | `22.0` | `8.0` | Horizontal knockback/fly-away distance in studs |
| `LaunchHeight` | number | `12.0` | `0` | Upward launch arc height in studs (`> 0` for `Launch`) |
| `DownDurationSec` | number | `1.4` | `0` | Player ground-down duration before `Getup` i-frames |
| `HitstopSec` | number | `0.08` | `0.04` | Impact freeze duration on hit |
| `CameraShakePreset` | enum | `None` / `Light` / `Medium` / `Heavy` / `Ultra` | `Medium` | Mapped to `CameraShakeDriver` |
| `CooldownSec` | number | `8.0` | `0` | Per-pattern reuse cooldown to ensure varied combat rhythm |
| `MinHpRatio` | number | `0.0` | `0.0` | Min Boss HP ratio (`0..1`) to allow selection |
| `MaxHpRatio` | number | `1.0` | `1.0` | Max Boss HP ratio (`0..1`) to allow selection (e.g. `0.5` for phase-2 finisher) |
| `EnrageWeightMult` | number | `1.8` | `1.0` | Weight multiplier when Boss is enraged |
| `RequiredUnbrokenPart` | string | `Tail` | `""` | If named `BreakPartId` is broken, pattern is skipped/disabled |
| `RequiredBrokenPart` | string | `Tail` | `""` | Optional replacement pattern enabled **only after** named `BreakPartId` is broken |
| `WeakenedByBrokenPart` | string | `Head` / `Back` / `Tail` | `""` | If named `BreakPartId` is broken, pattern remains usable with reduced damage/range below |
| `BrokenDamageMult` | number | `0.75` | `1.0` | Multiplier applied to pattern damage when `WeakenedByBrokenPart` is broken |
| `BrokenRangeMult` | number | `0.75` | `1.0` | Multiplier applied to pattern `HitboxRange`/`MoveDist` when `WeakenedByBrokenPart` is broken |

---

### 12. `DungeonDataSheet.xlsx` (3-Lane Slot-Instanced B1F–B15F — `TASK-075..079`)
*Note (`TASK-056..058`, `TASK-075..079`)*: Legacy `OriginY` column was removed. Loaded floor configs carry `originY = 0`; runtime instances resolve their vertical height from the creator's Lobby fence slot via `DungeonLayoutRules.originYForSlot(slotIndex) = -500 * slotIndex` (e.g., Slot 1 → `-500`, Slot 3 → `-1500`). On a 500-stud deck, the entrance portal sits at `z = +210`, boss entrance at `z = +30` (`PortalToBossDist = 180`), and circular boss arena center at `z = -59` (`BossArenaDiameter = 150`, radius `75`). The boss arena is permanently enclosed by a circular wall with **3 open doorways (`South`, `West`, `East`)** fed by 3 lanes (`Center` fast route, `Left` farming + Elite, `Right` farming + Buff Shrine); all 3 doorways seal only when the Boss acquires aggro and begins combat. Monsters do **not** respawn (`MobRespawnSec = 0`, `BossRespawnSec = 0`); packs spawn lazily on-demand as hunters approach.

| Column | Type | Example | Notes |
|---|---|---|---|
| `Floor` | int (PK) | `1` .. `15` | `1` = B1F, ..., `15` = B15F |
| `BossComedyPool` | ordered string | `G03;G05;G01` | 1–3 distinct G01–G08 IDs separated by semicolons. First is the signature. Empty disables automatic comedy. Runtime integration tracked in TASK-312/313. |
| `NameKey` | locKey | `Dungeon.Floor1.Name` | Localization key |
| `UnlockHunterLv` | int | `1` .. `94` | **Advisory Recommended Hunter Level** (displayed in UI; entry/join is gated by `floor <= highestClearedFloor + 1`, NOT a Hunter Level hard-lock) |
| `FloorMaxItemLv` | int | `10` .. `99` | Hard upper cap on `ItemStatLevel = math.min(HunterLevel, FloorMaxItemLv)` for equipment dropped on this floor |
| `UnlockEquipSlot` | string | `Head` / `Torso` / `Necklace` / `""` | Equipment slot unlocked upon gaining access to this floor (`B1..B8` = 8 Armor slots, `B9..B12` = 4 Drop Accessory slots, `B13..B15` = `""`) |
| `MaxPlayers` | int | `4` | Max concurrent players when instance is in `Party` mode (`Solo` caps at `1`) |
| `EntryMode` | enum | `Solo` / `Party` | Floor capability (`Solo` = solo-only, e.g. B1F; `Party` = supports creating as Solo or Party AND live `Solo -> Party` conversion mid-run, e.g. B2F–B15F; accepts Korean aliases `개인용` / `파티용`) |
| `BossArenaDiameter` | number | `150` | Circular boss arena diameter in studs (current sheet `150` on all 15 floors; layout code fallback `200`) |
| `PortalToBossDist` | number | `180` | Distance in studs from warp entrance portal (`z = +210`) to boss-area entrance (`z = +30`) |
| `MobPool` | list | `1:10;2:6` | Legacy fallback pool used only when `CenterPacks`/`LeftPacks`/`RightPacks` are all blank |
| `CenterPacks` | list | `1:6;1:4,2:2;2:6` | Center fast-route pack list (`;` separates packs, `,` mixes `MonsterId:Count` inside a pack; optional `@0.25` overrides normalized path `t ∈ [0..1]`) |
| `LeftPacks` | list | `1:5,2:2;2:5;11:1,2:4;2:5,3:2` | Left optional farming lane packs (includes `IsElite` monster IDs such as `11..13`) |
| `RightPacks` | list | `1:5,2:2;2:5;2:4,3:2;3:6` | Right optional farming lane packs (paired with the Right-lane Buff Shrine) |
| `SideFeatures` | list | `Left:Elite@0.50;Right:BuffShrine@0.50` | Optional lane landmarks/gimmicks (`<Lane>:<Kind>@<t>`) |
| `MobRespawnSec` | number | `0` | `0` = no respawn (permanent clear & prune after `deadGraceSec`) |
| `BossMonsterId` | int (FK) | `101` | Floor Boss `MonsterDataSheet.Id` |
| `BossRespawnSec` | number | `0` | `0` = no boss respawn (triggers 10s clear return countdown & locks party joins) |
| `HpMult2P` | number | `1.7` | HP multiplier at 2 players |
| `HpMult3P` | number | `2.4` | HP multiplier at 3 players |
| `HpMult4P` | number | `3.2` | HP multiplier at 4 players |

---

### 13. `EggDataSheet.xlsx` *(Capture Cages — Internal Table Name Retained for v2 Save Compatibility)*
| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `501` | Capture Cage ID (matches `ItemDataSheet.Id` if shown as item) |
| `NameKey` | locKey | `Egg.ForestEgg.Name` | Localization key (player-facing copy: tiered Capture Cage names) |
| `GradeId` | int (FK) | `1` .. `5` | Capture Cage material & aura tier (`1=Wood`, `2=Iron`, `3=Heavy Iron`, `4=Beast Bone & Rune`, `5=Sovereign Bone & Rune`) |
| `HatchSeconds` | number | `30` | Base taming timer in Pen before cage can be opened |
| `MonsterWeights` | list | `1:70;2:25;3:5` | `MonsterId:Weight` weighted capture/tame table |
| `MonsterGradeWeights` | list | `1:60;2:25;3:10;4:4;5:1` | `GradeId:Weight` rolled for the tamed beast's 5-Grade rating |

---

### 14. `FacilityUpgradeDataSheet.xlsx` (Pen Lv.1..15 & Training Dummy Lv.1..30)
| Column | Type | Example | Notes |
|---|---|---|---|
| `FacilityType` | enum | `Pen` / `Dummy` | Composite PK with `Level` |
| `Level` | int | `1..15` (`Pen`) / `1..30` (`Dummy`) | Upgrade level |
| `UpgradeGoldCost` | number | `100` .. `1.5e10` | BigNum Gold cost (8-byte Luau `number`) |
| `PenSlots` | int | `4` .. `18` | Max deployed monsters (`Pen` only) |
| `PenGoldMult` | number | `1.0` .. `66.8` | Gold production multiplier (`Pen` only) |
| `PenHatchSpeedMult` | number | `1.0` .. `2.12` | Capture Cage tame speed multiplier (`Pen` only) |
| `PenPrefabName` | string | `PenFence_Lv1` .. `PenFence_Lv15` | 15 Gym-themed Pen prefab tiers (`Pen` only; `Lv11..15` auto-fallback to `PenFence_Lv10` until authored) |
| `DummyExpPerHit` | number | `10` .. `3.47e12` | **BigNum Hunter EXP** gained per Training Dummy hit (`Dummy` only; replaces legacy `DummyMasteryPerHit`; loader retains fallback read of legacy column name during transition) |
| `DummyPrefabName` | string | `Dummy_Lv1` .. `Dummy_Lv15` | 15 Training Dummy visual tiers (`math.ceil(Level / 2)`, 1 new model every 2 levels; `Lv11..15` auto-fallback to `Dummy_Lv10` until authored) |

---

### 15. `HunterLevelDataSheet.xlsx` (Lv.1..99 BigNum EXP — Expandable)
- **Max Launch Level**: `99` (append `Lv.100+` rows seamlessly in live ops).
- **BigNum `RequiredExp`**: Stored as **8-byte Luau `number` (`BigNumberRules`, up to `1e250`)** — NO 32-bit int clamp. Follows the 3-phase online training retention curve (`5m=Lv5`, `10m=Lv10`, `30m=Lv18`, `1h=Lv24`, `2h=Lv30`, `6h=Lv37`, `1d=Lv50`, `1w=Lv75`, `1mo=Lv99`).
- **Base Stat Growth**: `BaseHP` and `BaseDamage` tuned via `tests/sim/HunterLevelRevampSim.spec.luau` so solo Boss TTK stays within `60–120s` across `Lv.1 / 10 / 30 / 50 / 75 / 99` without legacy `MasteryMult`.
- **Skill Points**: `SkillPointsReward = 1` on every level `1..99` (`99` SP at Lv 99).

| Column | Type | Example | Notes |
|---|---|---|---|
| `Level` | int (PK) | `1` .. `99` | Hunter Level (expandable `100+`) |
| `RequiredExp` | **number (BigNum)** | `600` .. `4.85e17` | 8-byte `number` EXP needed for next level (strictly monotonic positive finite `<= 1e250`) |
| `BaseHP` | number | `200` .. `4610` | Hunter base HP before `(Base + Gear) * (1 + Skill%)` |
| `BaseDamage` | number | `15` .. `603` | Hunter base Damage before `(Base + Gear) * (1 + Skill%)` |
| `SkillPointsReward` | int | `1` | Skill Tree points granted per level (`1` on all rows `1..99`) |

---

### 16. `SoundDataSheet.xlsx` (BGM, Combat, UI & System Audio SSOT)
Single Source of Truth for all client audio cues (ported & streamlined from `D:\KDefenceSimulator\src\ReplicatedStorage\Shared\Table\SoundDataSheet.xlsx`). Edit `AssetId`, volume, pitch range, cooldown, voice caps, 3D roll-off, fades, or `Enabled` directly in Excel and run `scripts/sync-content.ps1 -TablesOnly` — never hardcode audio AssetIds in Luau code.

| Column | Type | Example | Notes |
|---|---|---|---|
| `Id` | int (PK) | `10` | Positive unique integer; passed to `SoundVoiceBudget` as `RowId` |
| `SoundKey` | string (Unique) | `HitLight` | Cue identifier used by `SoundManager.playCue` / `playBgm` (excluded from localization key scan) |
| `Category` | enum | `BGM` / `UI` / `Combat` / `System` | Routes volume to `bgmVolume` (`BGM`) or `sfxVolume` (`UI`/`Combat`/`System`) and matching `SoundGroup` |
| `SpatialMode` | enum | `Global2D` / `World3D` | `Global2D` plays flat in `SoundService`; `World3D` plays at world `position` (falls back to 2D if `position` omitted) |
| `AssetId` | string (Text `@`) | `87929763070236` | Plain digits or `rbxassetid://...` (auto-normalized by `SoundTableLoader`). Blank / `0` = silent whitebox (no warnings). Keep Excel cell formatted as Text (`@`) to avoid scientific notation |
| `Volume` | number | `0.65` | Base volume (`0.0`–`1.0`), multiplied by Settings `sfxVolume`/`bgmVolume` and optional caller `volumeMult` |
| `PlaybackSpeedMin` | number | `0.94` | Min playback speed/pitch (`> 0`, `<= PlaybackSpeedMax`) |
| `PlaybackSpeedMax` | number | `1.06` | Max playback speed/pitch (randomized per play when `Min < Max`) |
| `Looped` | flag (`0`/`1`) | `0` / `1` | `1` for looping tracks (`BGM`), `0` for one-shot SFX |
| `Cooldown` | number | `0.05` | Minimum interval in seconds between triggers of this row (`>= 0`) |
| `MaxConcurrent` | int | `3` | Per-row concurrent voice cap (`>= 1`) enforced by `SoundVoiceBudget` |
| `Priority` | int | `0` .. `100` | Voice-stealing priority (`100` = highest; steals lower-priority or older voices when full) |
| `RollOffMinDistance` | number | `10` | 3D min roll-off studs (`0` required for `Global2D`; `> 0` for `World3D`) |
| `RollOffMaxDistance` | number | `90` | 3D max roll-off studs (`0` required for `Global2D`; `> RollOffMinDistance` for `World3D`) |
| `FadeIn` | number | `1.2` | Fade-in duration in seconds (`>= 0`; used for BGM crossfade & smooth starts) |
| `FadeOut` | number | `0.08` | Fade-out duration in seconds (`>= 0`; used at `MaxDuration` cutoff & `stopBgm`) |
| `MaxDuration` | number | `1.5` | Hard cutoff in seconds (`0` = full clip/looped `BGM`; `> 0` required for non-BGM SFX) |
| `Enabled` | flag (`0`/`1`) | `1` | Set to `0` in Excel to mute/disable a cue without deleting the row |
| `Notes` | string | `일반 공격 명중음` | Designer memo only (ignored at runtime) |

*Initial seeded keys*:
- **BGM**: `BgmLobby`, `BgmDungeon`, `BgmBoss`
- **Combat**: `HitLight`, `HitHeavy`, `HitCrit`, `Dodge`, `Evade`, `BossTelegraph`, `BossPartBreak`, `BossStun`, `BossKnockdown`, `PlayerDamaged`
- **System / UI**: `CageOpen`, `UiClick`, `UiOpen`, `UiClose`, `UiError`, `Reward`, `Upgrade`, `Common` (optional failed-asset fallback)

---

## 17. Player Persistence Schema v4 Contract (`Server.Core.DataConfig`)

`DataConfig` (`DocumentService v1.2.2`) evolves sequentially (`v1 -> v2 -> v3 -> v4`, all `backwardsCompatible = false`) while retaining internal legacy field names (`penEggs`, `eggId`, `hatchReadyAt`) for zero-downtime compatibility.

### New / Extended Types in Schema v4
```luau
export type ProfileCarriedCage = {
	uid: string,
	eggId: number,        -- FK -> EggDataSheet.Id (Capture Cage)
	acquiredAt: number,   -- unix timestamp
	sourceFloor: number,  -- dungeon floor where boss dropped this cage (1..15)
}

export type ProfileStoredCage = {
	uid: string,
	eggId: number,        -- FK -> EggDataSheet.Id
	acquiredAt: number,
	locked: boolean?,     -- optional protection flag
}
```

- **Item & Monster Lock Flag**: `ProfileMonster`, `ProfileWeapon`, `ProfileArmor`, and `ProfileAccessory` gain optional `locked: boolean?` (`nil` treated as `false` for backward compatibility). Locked entries, deployed `penMonsters`, and equipped gear are strictly rejected by Dismantle actions.
- **New `PlayerProfile` Fields (`schemaVersion = 4`)**:
  - `carryingCage: ProfileCarriedCage?` — Persisted immediately on boss cage drop; restored in the 1F Lobby if the player disconnects mid-carry; cleared (`nil`) only when placed into `penEggs` or stored into `cageInventory`.
  - `cageInventory: { ProfileStoredCage }` — Dedicated Capture Cage storage bounded by `CageInventoryMaxSlots` (default `20`).
- **Entry / PVP Lock Invariant**:
  - `isEntryBlocked(profile, maxCageSlots)` returns `true` whenever `profile.carryingCage ~= nil` OR `#profile.cageInventory >= maxCageSlots`.
  - Blocked players cannot enter any Dungeon floor and cannot toggle 1F Lobby PVP to `On`.
- **Migration `v3 -> v4`**:
  - Preserves all v3 fields untouched, sets `schemaVersion = 4`, initializes `carryingCage = nil` (if absent), `cageInventory = {}` (if absent), and keeps `locked = nil` on existing entries.

### Schema v5 Contract (`TASK-069` — 14-Slot Diablo Affixes & Slot Alignment)
```luau
export type EquipmentStatKey =
	"AttackPower"
	| "CritRate"
	| "Focus"
	| "MaxHP"
	| "Defense"
	| "MoveSpeed"
	| "EvadeDistance"
	| "EnergyGain"
	| "SkillHealBonus"
	| "EnclosureGoldRate"
	| "DummyMasteryRate"

export type ProfileAffix = {
	statKey: EquipmentStatKey,
	value: number,        -- continuous flat/decimal OR positive integer stage points (1..2)
	isFixed: boolean?,    -- true for slot-guaranteed fixed stat; nil/false for rolled random affix
}
```
- **Extended Gear Instances (`schemaVersion = 5`)**:
  - `ProfileWeapon`, `ProfileArmor`, and `ProfileAccessory` all gain `affixes: { ProfileAffix }?` (compact array of fixed + random rolled affixes; max 8 entries).
  - `ProfileArmor.slot` updates to `"Head" | "Shoulder" | "Torso" | "Bracers" | "Hands" | "Belt" | "Legs" | "Feet"`.
  - `ProfileAccessory.slot` updates to `"Necklace" | "Earring" | "Ring" | "Charm"`; `equippedAccessories` keys become `"Necklace" | "Earring" | "RingL" | "RingR" | "Charm"`. Legacy `damage / hp / criRate` fields on `ProfileAccessory` remain optional (`number?`) or hydrated into `affixes` during migration.
### Clean Dev Reset Persistence Contract (Schema v6 — Hunter Level Revamp)
*Pre-launch clean reset (bump `DataConfig` `storeName`/`keyPrefix` version; no v5->v6 migration code needed; existing schema fields kept intact for type compatibility).*
- **New `PlayerProfile` Fields**:
  - `highestClearedFloor: number` (`0..15`, default `0`) — Single source of truth for Dungeon access (`floor <= highestClearedFloor + 1`) and Equipment Slot unlocks (`B1..B12`).
  - `expPassTier: number` (`0..5`, default `0`) — Cached highest owned Step-Up EXP Gamepass tier (`2^expPassTier` multiplier: `1x / 2x / 4x / 8x / 16x / 32x`), reconciled with `MarketplaceService:UserOwnsGamePassAsync` on join.
  - `monthlyBoostExpiresAt: number` (`0` or unix timestamp) — Wall-clock expiration for the **30-Day Personal Monthly Boost (`299 R$`, DevProduct)**: grants `2x` EXP (multiplicative with Step-Up) + `2x` Boss/Elite equipment & material drop rolls (Capture Cage fixed at `1`). Repurchasing extends `max(now, monthlyBoostExpiresAt) + 30 * 86400`.
  - `processedReceipts: { [string]: number }` — Bounded idempotent receipt ledger (`PurchaseId -> processedAt`) for `ProcessReceipt` safety (pattern from `D:\KDefenceSimulator\src\ReplicatedStorage\Shared\ReceiptLedger.luau`).
- **Per-Item Field Extension**:
  - `ProfileWeapon`, `ProfileArmor`, and `ProfileAccessory` gain `itemLevel: number?` (clamped `1..99`, equals `math.min(hunterLevel, FloorMaxItemLv[floor])` at drop time).
- **Removed Runtime Influence**: `masteryByWeapon` remains optional/unused in profile schema and no longer contributes to damage or HUD.

---

### 18. `MobWeaponDataSheet.xlsx` (Lightweight Field Mob Weapons — Melee & Projectile)
Reusable weapon definitions mounted onto Humanoid-less R15 field mobs (`MonsterDataSheet.MobWeaponId`) so 100+ simultaneous field mobs can swing melee weapons or fire lightweight pooled projectiles with Excel-tuned timing.

| Column | Type | Example | Default | Notes |
|---|---|---|---|---|
| `Id` | int (PK) | `1` | — | Mob weapon ID (`MonsterDataSheet.MobWeaponId` FK) |
| `Code` | string | `Sword_Basic` | — | Unique internal code |
| `PrefabName` | string | `Sword1` | `""` | Prefab (`MeshPart` or `Model`) in `ServerStorage/Prefabs/MonsterWeapon` (auto-prefixed `MonsterWeapon/` unless already a path; usable by any monster on any stage) |
| `AttackMode` | enum | `Melee` / `Projectile` / `Lob` | `Melee` | Lob locks XZ at release, hits eligible hunters once within HitRadius at landing, and uses ProjectileMaxRange / ProjectileSpeed seconds of flight at all distances. Shot range 0.25–1023 studs and speed > 0. |
| `AttackRange` | number | `6.0` (Melee) / `26.0` (Projectile) | `5.5` | Attack initiation distance (studs) |
| `AttackCooldownSec` | number | `1.4` | `1.4` | Base time between attack starts (sec; divided by `Monster.AttackSpeedMult`) |
| `AttackDurationSec` | number | `0.72` | `0.75` | Full attack animation duration (sec; used to normalize R15 attack clip playback speed) |
| `HitTimingSec` | number | `0.34` | `0.30` | Delay from attack start until melee hit check or projectile spawn (sec; `0 <= HitTimingSec <= AttackDurationSec`) |
| `HitRadius` | number | `3.5` (Melee) / `1.8` (Projectile) | `2.5` | Melee reach tolerance or projectile collision radius (studs) |
| `HitAngleDeg` | number | `110` (Melee) / `0` (Projectile) | `110` | Melee forward cone full angle in degrees (`0` / ignored for `Projectile`) |
| `ProjectileSpeed` | number | `38` | `36` | Projectile travel speed in studs/sec (`Projectile` mode only) |
| `ProjectileMaxRange` | number | `34` | `32` | Max projectile travel distance in studs before expiring (`Projectile` mode only) |
| `ProjectilePrefabName` | string | `""` / `Proj_Bolt_01` | `""` | Optional projectile visual prefab in `ServerStorage/Prefabs` (blank -> pooled procedural neon part) |
| `ProjectileColorHex` | string | `#38BDF8` | `#F59E0B` | Tint color for pooled procedural projectile |
| `AttackAnimClip` | string | `Mob_R15_Attack_Melee` | `""` | R15 attack clip played on `AnimationController.Animator` |
| `GripOffsetPos` | string | `-0.1,-0.255,-1.1` | `0,0,0` | Comma-separated `x,y,z` offset in `RightHand` local space (used when weapon has no `WeaponGrip` Attachment) |
| `GripOffsetRotDeg` | string | `0,0,90` | `0,0,0` | Comma-separated `rx,ry,rz` Euler degrees in `RightHand` local space (used when weapon has no `WeaponGrip` Attachment) |

Authored field rows (`Id` / `Code` / `PrefabName` / `AttackMode` / clip / shot path):

| Id | Code | PrefabName | AttackMode | AttackAnimClip | ProjectilePrefabName |
|---|---|---|---|---|---|
| 1 | `Sword_Basic` | `Sword1` | `Melee` | `Mob_R15_Attack_Melee` | |
| 2 | `Sword_Heavy` | `DumbbellHammer` | `Melee` | `Mob_R15_Attack_Slam` | |
| 3 | `Wand_Bolt` | `ProteinWand` | `Projectile` | `Mob_R15_Attack_Ranged` | `MonsterWeapon/ShotProtein` |
| 4 | `Kettle_Lob` | `Kettlebell` | `Lob` | `Mob_R15_Attack_Throw` | `MonsterWeapon/ShotKettlebell` |
| 5 | `Spear_Thrust` | `BarbellSpear` | `Melee` | `Mob_R15_Attack_Thrust` | |
| 6 | `Crossbow_Bolt` | `WristCrossbow` | `Projectile` | `Mob_R15_Attack_Shoot` | `MonsterWeapon/ShotBolt` |
| 7 | `Spear_Charge` | `BarbellSpear` | `Melee` | `Mob_R15_Attack_Charge` | |

Weapon `2` keeps `Sword_Heavy` and the original numeric timings. Weapons `5` and `7` share the BarbellSpear approach group. Lob uses the ranged clip fallback. Grip fallback columns stay valid when `WeaponGrip` is present.


## Boss presentation and training data (TASK-155–160)

| Workbook | Fields and contract |
|---|---|
| DungeonDataSheet | BossScale multiplies authored scale once, by Floor. |
| ConstDataSheet | TutorialBossScale = 0.75. LobbyPlotDepth = 130, LobbyPlotCenterDist = 170, LobbyPlotDummyOffset = 74. Door radius 105, dummy radius 96. |
| GradeDataSheet | PenBossScale in grade order = 0.50, 0.55, 0.60, 0.675, 0.75. |
| MonsterDataSheet | PenBodyScale in [0.9, 1.1]. Tamed boss size = authored scale × PenBossScale × PenBodyScale. |
| BossPartDataSheet | TailType (Round, Straight, CurlUp, Droop), TailColorHex, TailAccentColorHex, TailScale. The only damage part remains Tail. |
| EggDataSheet | Preserve legacy 503. New 504 → Buff Chick 100 (`GradeId = 1`, `MonsterGradeWeights = 1:100` so tutorial clear always hatches Common at minimum scale `0.45×`) and 505 → Iron Rabbit 101 (keeps existing 1..5 grade weights) each have one weighted species outcome. |
| BossCutsceneDataSheet | Situation selects AnimationGroup. CutsceneCode and CameraPreset identify the shot for authors. Camera choreography is implemented by the client. |
| BossAnimationDataSheet | Add variants by repeating AnimationGroup. AnimClip, PropType, SfxCue, positive Weight and CycleSec. Pen cycles require positive seconds. Intro/defeat use their shared shot durations. |

The server samples positive weights, excluding the previous clip when another is available. Boss 101 retains the legacy localization key. New species need their own registered MonsterId, drop pool, prefab, part and pattern rows before switching DungeonDataSheet.BossMonsterId.
